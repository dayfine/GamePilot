(* Session and replay rules on short hand-written wire logs. *)

let expect name ok =
  if ok then Printf.printf "ok %s\n" name else failwith ("FAILED " ^ name)

(* The log of these lines; a bad line fails the test. *)
let log_of_lines lines =
  match Replay.log_of_lines lines with Ok log -> log | Error e -> failwith e

let hello =
  [
    {|{"dir":"in","t_ms":0,"msg":{"jsonrpc":"2.0","id":1,"method":"hello","params":{"protocol":1,"client":"gamepilot-programs/0.1"}}}|};
    {|{"dir":"out","t_ms":0,"msg":{"jsonrpc":"2.0","id":1,"result":{"protocol":1,"daemon":"gamepilot-daemon/0.1","backend":{"kind":"mgba","game_code":"BPRE","frame_rate":59.7275,"width":240,"height":160,"viewport":{"x":0,"y":0,"w":1,"h":1},"game_size":{"width":240,"height":160}},"probe_kinds":["core.color_stats@1"]}}}|};
    {|{"dir":"in","t_ms":0,"msg":{"jsonrpc":"2.0","id":2,"method":"backend.load_state","params":{"path":"state.ss"}}}|};
    {|{"dir":"out","t_ms":1,"msg":{"jsonrpc":"2.0","id":2,"result":{"seq":500,"load":2}}}|};
  ]

let frame ~seq ~load =
  Printf.sprintf
    {|{"dir":"out","t_ms":%d,"msg":{"jsonrpc":"2.0","method":"frame","params":{"seq":%d,"load":%d,"t_ms":%d,"probes":{}}}}|}
    seq seq load seq

(* A frame from before the load that arrives after its reply shows the old
   state; await must skip it. *)
let () =
  let log =
    log_of_lines (hello @ [ frame ~seq:9000 ~load:1; frame ~seq:501 ~load:2 ])
  in
  let first_frame () =
    ignore (Effects.load_state "state.ss" : int);
    Effects.await ~timeout_ms:1000 (fun _ -> true)
  in
  expect "frame from before load_state is ignored"
    (match Replay.run log first_frame with
    | Effects.Holds m -> m.seq = 501
    | Effects.Timeout -> false)

(* A program that stops before sending every recorded request diverges and
   names the first request it did not send. *)
let () =
  let log =
    log_of_lines
      (hello
      @ [
          {|{"dir":"in","t_ms":2,"msg":{"jsonrpc":"2.0","id":3,"method":"submit","params":{"batch_id":"b1","commands":[{"press":["A"],"hold_ms":100,"cooldown_ms":100}]}}}|};
        ])
  in
  match Replay.run log (fun () -> Effects.load_state "state.ss") with
  | _ -> failwith "FAILED replay accepted a run missing a recorded submit"
  | exception Replay.Divergence e ->
      print_endline e;
      expect "missing recorded request -> divergence"
        (Strings.Contains.substring e "line 5"
        && Strings.Contains.substring e "submit (id 3)")

(* A reader that misses on the recorded frames times out where the live run
   pressed next; the program then fails on its own path, which is its outcome,
   not a divergence, even though it never sends the recorded press. *)
let () =
  let log =
    log_of_lines
      (hello
      @ [
          frame ~seq:501 ~load:2;
          {|{"dir":"in","t_ms":2,"msg":{"jsonrpc":"2.0","id":3,"method":"submit","params":{"batch_id":"b1","commands":[{"press":["B"],"hold_ms":100,"cooldown_ms":100}]}}}|};
          frame ~seq:502 ~load:2;
        ])
  in
  let reader_misses () =
    ignore (Effects.load_state "state.ss" : int);
    Effects.await ~timeout_ms:1000 (fun _ -> false)
  in
  expect "reader miss -> program's own timeout, not a divergence"
    (match Replay.run log reader_misses with
    | Effects.Timeout -> true
    | Effects.Holds _ -> false)

(* [race]: a batch run while a reader watches the frames. *)

let submit_b1 =
  [
    {|{"dir":"in","t_ms":2,"msg":{"jsonrpc":"2.0","id":3,"method":"submit","params":{"batch_id":"b1","commands":[{"press":["Up"],"hold_ms":500,"cooldown_ms":0}]}}}|};
    {|{"dir":"out","t_ms":2,"msg":{"jsonrpc":"2.0","id":3,"result":{"batch_id":"b1","start_seq":501}}}|};
  ]

let batch_done ~batch_id ~seq =
  Printf.sprintf
    {|{"dir":"out","t_ms":%d,"msg":{"jsonrpc":"2.0","method":"batch_done","params":{"batch_id":"%s","seq":%d,"t_ms":%d}}}|}
    seq batch_id seq seq

let cancel_request ~id =
  Printf.sprintf
    {|{"dir":"in","t_ms":0,"msg":{"jsonrpc":"2.0","id":%d,"method":"cancel","params":{}}}|}
    id

let cancel_reply ~id ~seq =
  Printf.sprintf
    {|{"dir":"out","t_ms":%d,"msg":{"jsonrpc":"2.0","id":%d,"result":{"released_seq":%d}}}|}
    seq id seq

let hold_up = [ Wire.press ~hold_ms:500 ~cooldown_ms:0 [ Up ] ]

(* Stops on the frame numbered [seq]. *)
let race_until_seq seq () =
  ignore (Effects.load_state "state.ss" : int);
  Effects.race hold_up ~stop:(fun m -> m.seq = seq)

let raced_text = function
  | Effects.Finished d -> Printf.sprintf "finished %s at %d" d.batch_id d.seq
  | Effects.Stopped m -> Printf.sprintf "stopped at %d" m.seq

(* No frame stops it: the batch's batch_done ends the race, and nothing is
   cancelled. *)
let () =
  let log =
    log_of_lines
      (hello @ submit_b1
      @ [
          frame ~seq:501 ~load:2;
          frame ~seq:502 ~load:2;
          batch_done ~batch_id:"b1" ~seq:530;
        ])
  in
  let r = raced_text (Replay.run log (race_until_seq 999)) in
  print_endline r;
  expect "race without a stop -> finished" (r = "finished b1 at 530")

(* The reader holds on frame 502: the program cancels there, and the frames
   after the stop are not the program's business. *)
let () =
  let log =
    log_of_lines
      (hello @ submit_b1
      @ [
          frame ~seq:501 ~load:2;
          frame ~seq:502 ~load:2;
          cancel_request ~id:4;
          frame ~seq:503 ~load:2;
          cancel_reply ~id:4 ~seq:503;
        ])
  in
  let r = raced_text (Replay.run log (race_until_seq 502)) in
  print_endline r;
  expect "race stopped mid-batch -> cancel sent" (r = "stopped at 502")

(* The batch ended on its way while the cancel was in flight: its batch_done
   comes before the cancel's reply, and the race still says stopped. The next
   batch then runs to its own batch_done, not the stale one. *)
let () =
  let log =
    log_of_lines
      (hello @ submit_b1
      @ [
          frame ~seq:502 ~load:2;
          cancel_request ~id:4;
          batch_done ~batch_id:"b1" ~seq:503;
          frame ~seq:503 ~load:2;
          cancel_reply ~id:4 ~seq:503;
          {|{"dir":"in","t_ms":3,"msg":{"jsonrpc":"2.0","id":5,"method":"submit","params":{"batch_id":"b2","commands":[{"press":["Up"],"hold_ms":500,"cooldown_ms":0}]}}}|};
          {|{"dir":"out","t_ms":3,"msg":{"jsonrpc":"2.0","id":5,"result":{"batch_id":"b2","start_seq":504}}}|};
          batch_done ~batch_id:"b2" ~seq:534;
        ])
  in
  let stop_then_submit () =
    let first = race_until_seq 502 () in
    let latest = match Effects.read () with Some m -> m.seq | None -> -1 in
    let second = Effects.submit hold_up in
    Printf.sprintf "%s, latest %d, then %s at %d" (raced_text first) latest
      second.batch_id second.seq
  in
  let r = Replay.run log stop_then_submit in
  print_endline r;
  expect "batch_done before the cancel reply -> stopped, next batch its own"
    (r = "stopped at 502, latest 503, then b2 at 534")

(* The reader misses the frame the live run stopped on: the program waits on
   while the recorded client cancelled, which is a divergence, not a pass. *)
let () =
  let log =
    log_of_lines
      (hello @ submit_b1
      @ [
          frame ~seq:502 ~load:2;
          cancel_request ~id:4;
          cancel_reply ~id:4 ~seq:503;
        ])
  in
  match Replay.run log (race_until_seq 999) with
  | r -> failwith ("FAILED replay accepted a missed stop: " ^ raced_text r)
  | exception Replay.Divergence e ->
      print_endline e;
      expect "missed stop -> divergence"
        (Strings.Contains.substring e "cancel (id 4)")

(* [probe.upload_template]: each PNG goes up once per connection, and a replay
   checks the bytes the program uploads against the recorded ones. *)

let hash_a = String.make 64 'a'

let upload_png_a =
  [
    {|{"dir":"in","t_ms":2,"msg":{"jsonrpc":"2.0","id":3,"method":"probe.upload_template","params":{"png":"cG5nLUE="}}}|};
    Printf.sprintf
      {|{"dir":"out","t_ms":2,"msg":{"jsonrpc":"2.0","id":3,"result":{"template":"%s"}}}|}
      hash_a;
  ]

let upload_twice second () =
  ignore (Effects.load_state "state.ss" : int);
  let first = Effects.upload_template "png-A" in
  (first, Effects.upload_template second)

(* The second upload of the same bytes sends nothing (the log has one
   request) and returns the first hash. *)
let () =
  let log = log_of_lines (hello @ upload_png_a) in
  let first, second = Replay.run log (upload_twice "png-A") in
  expect "same template twice -> one upload, same hash"
    (first = hash_a && second = hash_a)

(* A program that uploads other bytes than the live run did diverges. *)
let () =
  let log = log_of_lines (hello @ upload_png_a) in
  match
    Replay.run log (fun () ->
        ignore (Effects.load_state "state.ss" : int);
        Effects.upload_template "png-B")
  with
  | _ -> failwith "FAILED replay accepted an upload of other bytes"
  | exception Replay.Divergence e ->
      print_endline e;
      expect "other template bytes -> divergence"
        (Strings.Contains.substring e "line 5"
        && Strings.Contains.substring e "template differs")

(* [unsubscribe]: [with_probes] unsubscribes after the reader is done, the
   latest frame drops the probe, and a replay checks the ids. *)

let subscribe_p_then_unsubscribe =
  [
    {|{"dir":"in","t_ms":2,"msg":{"jsonrpc":"2.0","id":3,"method":"subscribe","params":{"probes":[{"id":"p","kind":"core.color_stats@1","box":{"x":0,"y":0,"w":1,"h":1},"delivery":"latest"}]}}}|};
    {|{"dir":"out","t_ms":2,"msg":{"jsonrpc":"2.0","id":3,"result":{"subscribed":["p"]}}}|};
    {|{"dir":"out","t_ms":3,"msg":{"jsonrpc":"2.0","method":"frame","params":{"seq":502,"load":2,"t_ms":3,"probes":{"p":{"kind":"core.color_stats@1","mean":[1,2,3],"stddev":[0,0,0]}}}}}|};
    {|{"dir":"in","t_ms":4,"msg":{"jsonrpc":"2.0","id":4,"method":"unsubscribe","params":{"ids":["p"]}}}|};
    {|{"dir":"out","t_ms":4,"msg":{"jsonrpc":"2.0","id":4,"result":{"unsubscribed":["p"]}}}|};
  ]

let p_probe =
  Wire.color_stats_probe ~id:"p"
    ~box:{ x = 0.; y = 0.; w = 1.; h = 1. }
    ~delivery:Latest

let read_p_once ~unsubscribe_ids () =
  ignore (Effects.load_state "state.ss" : int);
  ignore (Effects.subscribe [ p_probe ] : string list);
  let has_p m = Effects.probe m "p" <> None in
  let awaited = Effects.await ~timeout_ms:1000 has_p in
  ignore (Effects.unsubscribe unsubscribe_ids : string list);
  (awaited, Effects.read ())

let () =
  let log = log_of_lines (hello @ subscribe_p_then_unsubscribe) in
  let read_with_probes () =
    ignore (Effects.load_state "state.ss" : int);
    let awaited =
      Effects.with_probes [ p_probe ] (fun () ->
          Effects.await ~timeout_ms:1000 (fun m -> Effects.probe m "p" <> None))
    in
    (awaited, Effects.read ())
  in
  expect "with_probes unsubscribes; the latest frame drops the probe"
    (match Replay.run log read_with_probes with
    | Effects.Holds _, Some latest -> Effects.probe latest "p" = None
    | _ -> false)

let () =
  let log = log_of_lines (hello @ subscribe_p_then_unsubscribe) in
  match Replay.run log (read_p_once ~unsubscribe_ids:[ "q" ]) with
  | _ -> failwith "FAILED replay accepted an unsubscribe of other ids"
  | exception Replay.Divergence e ->
      print_endline e;
      expect "other unsubscribe ids -> divergence"
        (Strings.Contains.substring e "ids differs")

(* New probes: ones the recording never had. Refused by default; allowed by
   id, they read missing and their unsubscribe matches the log's. *)
let q_probe =
  Wire.color_stats_probe ~id:"q"
    ~box:{ x = 0.; y = 0.; w = 1.; h = 1. }
    ~delivery:Latest

(* Subscribes [probes], waits for [p], then unsubscribes [unsubscribe_ids];
   whether [q] read. *)
let read_p_with ~probes ~unsubscribe_ids () =
  ignore (Effects.load_state "state.ss" : int);
  ignore (Effects.subscribe probes : string list);
  let awaited =
    Effects.await ~timeout_ms:1000 (fun m -> Effects.probe m "p" <> None)
  in
  ignore (Effects.unsubscribe unsubscribe_ids : string list);
  match awaited with
  | Effects.Holds m -> Effects.probe m "q" <> None
  | Effects.Timeout -> false

(* The divergence of [program] on [log], else a failure named [name]. *)
let divergence ?new_probes ?new_templates ~name log program =
  match Replay.run ?new_probes ?new_templates log program with
  | _ -> failwith ("FAILED replay accepted " ^ name)
  | exception Replay.Divergence e ->
      print_endline e;
      e

let () =
  let log = log_of_lines (hello @ subscribe_p_then_unsubscribe) in
  let e =
    divergence ~name:"a new probe by default" log
      (read_p_with ~probes:[ p_probe; q_probe ] ~unsubscribe_ids:[ "p"; "q" ])
  in
  expect "a new probe, not allowed -> divergence naming it"
    (Strings.Contains.substring e "probes differs"
    && Strings.Contains.substring e "subscribe (id 3) [p, q]")

let () =
  let log = log_of_lines (hello @ subscribe_p_then_unsubscribe) in
  expect "an allowed new probe matches the log and reads missing"
    (not
       (Replay.run ~new_probes:(Allowed [ "q" ]) log
          (read_p_with ~probes:[ p_probe; q_probe ]
             ~unsubscribe_ids:[ "p"; "q" ])))

let () =
  let log = log_of_lines (hello @ subscribe_p_then_unsubscribe) in
  let s_probe = { q_probe with id = "s" } in
  let e =
    divergence ~new_probes:(Allowed [ "q" ]) ~name:"a new probe not listed" log
      (read_p_with ~probes:[ p_probe; s_probe ] ~unsubscribe_ids:[ "p"; "s" ])
  in
  expect "a new probe other than the allowed -> divergence"
    (Strings.Contains.substring e "probes differs")

let () =
  let log = log_of_lines (hello @ subscribe_p_then_unsubscribe) in
  let e =
    divergence ~new_probes:(Allowed [ "q" ]) ~name:"an allowed probe unused" log
      (read_p_with ~probes:[ p_probe ] ~unsubscribe_ids:[ "p" ])
  in
  expect "an allowed probe never subscribed -> divergence"
    (Strings.Contains.substring e "never subscribed the allowed new probes [q]")

(* A probe that reuses a logged id with another box is not new: it must match
   the log's, even with its id allowed. *)
let () =
  let log = log_of_lines (hello @ subscribe_p_then_unsubscribe) in
  let other_p = { p_probe with box = { x = 0.5; y = 0.; w = 0.5; h = 1. } } in
  let e =
    divergence ~new_probes:(Allowed [ "p" ]) ~name:"a logged id reused" log
      (read_p_with ~probes:[ p_probe; other_p ] ~unsubscribe_ids:[ "p" ])
  in
  expect "a new probe reusing a logged id -> divergence"
    (Strings.Contains.substring e "probes differs")

(* The log subscribes [q] too, but only later: [q] is new in the first
   subscribe, and the later one matches as it is. *)
let subscribe_q_then_unsubscribe =
  [
    {|{"dir":"in","t_ms":5,"msg":{"jsonrpc":"2.0","id":5,"method":"subscribe","params":{"probes":[{"id":"q","kind":"core.color_stats@1","box":{"x":0,"y":0,"w":1,"h":1},"delivery":"latest"}]}}}|};
    {|{"dir":"out","t_ms":5,"msg":{"jsonrpc":"2.0","id":5,"result":{"subscribed":["q"]}}}|};
    {|{"dir":"in","t_ms":6,"msg":{"jsonrpc":"2.0","id":6,"method":"unsubscribe","params":{"ids":["q"]}}}|};
    {|{"dir":"out","t_ms":6,"msg":{"jsonrpc":"2.0","id":6,"result":{"unsubscribed":["q"]}}}|};
  ]

let () =
  let log =
    log_of_lines
      (hello @ subscribe_p_then_unsubscribe @ subscribe_q_then_unsubscribe)
  in
  expect "an allowed probe the log subscribes only later reads missing"
    (not
       (Replay.run ~new_probes:(Allowed [ "q" ]) log (fun () ->
            let read =
              read_p_with ~probes:[ p_probe; q_probe ]
                ~unsubscribe_ids:[ "p"; "q" ] ()
            in
            ignore (Effects.subscribe [ q_probe ] : string list);
            ignore (Effects.unsubscribe [ "q" ] : string list);
            read)))

(* The log subscribes [p; r] and unsubscribes only [p], so [r] stays in its
   frames. Unsubscribing [r] too is not a new probe's unsubscribe: a live run
   would stop reading [r]. *)
let subscribe_p_r_then_unsubscribe_p =
  [
    {|{"dir":"in","t_ms":2,"msg":{"jsonrpc":"2.0","id":3,"method":"subscribe","params":{"probes":[{"id":"p","kind":"core.color_stats@1","box":{"x":0,"y":0,"w":1,"h":1},"delivery":"latest"},{"id":"r","kind":"core.color_stats@1","box":{"x":0,"y":0,"w":1,"h":1},"delivery":"latest"}]}}}|};
    {|{"dir":"out","t_ms":2,"msg":{"jsonrpc":"2.0","id":3,"result":{"subscribed":["p","r"]}}}|};
    {|{"dir":"out","t_ms":3,"msg":{"jsonrpc":"2.0","method":"frame","params":{"seq":502,"load":2,"t_ms":3,"probes":{"p":{"kind":"core.color_stats@1","mean":[1,2,3],"stddev":[0,0,0]},"r":{"kind":"core.color_stats@1","mean":[1,2,3],"stddev":[0,0,0]}}}}}|};
    {|{"dir":"in","t_ms":4,"msg":{"jsonrpc":"2.0","id":4,"method":"unsubscribe","params":{"ids":["p"]}}}|};
    {|{"dir":"out","t_ms":4,"msg":{"jsonrpc":"2.0","id":4,"result":{"unsubscribed":["p"]}}}|};
  ]

let () =
  let log = log_of_lines (hello @ subscribe_p_r_then_unsubscribe_p) in
  let r_probe = { p_probe with id = "r" } in
  let e =
    divergence ~new_probes:(Allowed [ "r" ]) ~name:"an unsubscribe of a kept id"
      log
      (read_p_with ~probes:[ p_probe; r_probe ] ~unsubscribe_ids:[ "p"; "r" ])
  in
  expect "unsubscribing a probe the log kept -> divergence"
    (Strings.Contains.substring e "ids differs")

(* New template uploads: ones the recording never had. Refused by default;
   allowed by name, the replay answers them, and the program's later request
   ids run one ahead of the log's. *)
let new_template : Replay.new_template = { name = "n.png"; png = "png-N" }

(* Uploads [png], then subscribes [p] and waits for it; the upload's hash and
   whether [p] read. *)
let upload_then_read_p png () =
  ignore (Effects.load_state "state.ss" : int);
  let hash = Effects.upload_template png in
  ignore (Effects.subscribe [ p_probe ] : string list);
  let awaited =
    Effects.await ~timeout_ms:1000 (fun m -> Effects.probe m "p" <> None)
  in
  ignore (Effects.unsubscribe [ "p" ] : string list);
  (hash, awaited <> Effects.Timeout)

let () =
  let log = log_of_lines (hello @ subscribe_p_then_unsubscribe) in
  let hash, read =
    Replay.run ~new_templates:[ new_template ] log (upload_then_read_p "png-N")
  in
  expect "an allowed new upload is answered, the log's requests follow"
    (hash = Digest.to_hex (Digest.string "png-N") && read)

let () =
  let log = log_of_lines (hello @ subscribe_p_then_unsubscribe) in
  let e =
    divergence ~name:"a new upload by default" log (upload_then_read_p "png-N")
  in
  expect "a new upload, not allowed -> divergence"
    (Strings.Contains.substring e "method differs"
    && Strings.Contains.substring e "probe.upload_template")

let () =
  let log = log_of_lines (hello @ subscribe_p_then_unsubscribe) in
  let e =
    divergence ~new_templates:[ new_template ] ~name:"another new upload" log
      (upload_then_read_p "png-O")
  in
  expect "a new upload other than the allowed -> divergence"
    (Strings.Contains.substring e "method differs")

let () =
  let log = log_of_lines (hello @ subscribe_p_then_unsubscribe) in
  let e =
    divergence ~new_templates:[ new_template ] ~name:"an allowed upload unused"
      log
      (read_p_with ~probes:[ p_probe ] ~unsubscribe_ids:[ "p" ])
  in
  expect "an allowed template never uploaded -> divergence"
    (Strings.Contains.substring e
       "never uploaded the allowed new templates [n.png]")

let () =
  let log = log_of_lines (hello @ upload_png_a) in
  let e =
    divergence
      ~new_templates:[ { name = "a.png"; png = "png-A" } ]
      ~name:"an allowed upload the log has" log
      (fun () -> Effects.upload_template "png-A")
  in
  expect "allowing a template the log uploads -> divergence"
    (Strings.Contains.substring e "a.png is uploaded in the log already")

(* [probe.upload_point_map]: a replay gives back the recorded map's hash, and
   checks the program's bytes. *)

let upload_map_a =
  [
    {|{"dir":"in","t_ms":2,"msg":{"jsonrpc":"2.0","id":3,"method":"probe.upload_point_map","params":{"points":"cG5nLUE=","descriptors":"cG5nLUE="}}}|};
    Printf.sprintf
      {|{"dir":"out","t_ms":2,"msg":{"jsonrpc":"2.0","id":3,"result":{"map":"%s"}}}|}
      hash_a;
  ]

let upload_map descriptors () =
  ignore (Effects.load_state "state.ss" : int);
  Effects.Camera_place.upload_map ~points:"png-A" ~descriptors

let () =
  let log = log_of_lines (hello @ upload_map_a) in
  expect "a point map's upload replays with its hash"
    (Replay.run log (upload_map "png-A") = hash_a)

let () =
  let log = log_of_lines (hello @ upload_map_a) in
  let e = divergence ~name:"another point map" log (upload_map "png-B") in
  expect "other descriptors -> divergence"
    (Strings.Contains.substring e "point map differs")

(* v1.4: a frame carries only the results that changed; the session keeps the
   others, so a reader still sees every subscribed probe. *)
let () =
  let stats mean =
    Printf.sprintf
      {|{"kind":"core.color_stats@1","mean":[%d,0,0],"stddev":[0,0,0]}|} mean
  in
  let frame_with ~seq probes =
    Printf.sprintf
      {|{"dir":"out","t_ms":%d,"msg":{"jsonrpc":"2.0","method":"frame","params":{"seq":%d,"load":2,"t_ms":%d,"probes":{%s}}}}|}
      seq seq seq probes
  in
  let log =
    log_of_lines
      (hello
      @ [
          frame_with ~seq:501
            (Printf.sprintf {|"p":%s,"q":%s|} (stats 1) (stats 2));
          frame_with ~seq:502 (Printf.sprintf {|"q":%s|} (stats 3));
          frame_with ~seq:503 "";
        ])
  in
  let red m id =
    match Effects.probe m id with
    | Some (Wire.Color_stats { mean; _ }) -> Some mean.r
    | _ -> None
  in
  let third_frame () =
    ignore (Effects.load_state "state.ss" : int);
    Effects.await ~timeout_ms:1000 (fun m -> m.seq = 503)
  in
  expect "a frame keeps the results it does not repeat"
    (match Replay.run log third_frame with
    | Effects.Holds m ->
        red m "p" = Some 1.
        && red m "q" = Some 3.
        && List.map fst m.probes = [ "p"; "q" ]
    | Effects.Timeout -> false)

(* A stopped run replays as it ran: the logged stop ends the program's wait
   at the same point, and its watch notifications, which the daemon keeps off
   the wire log, are not expected there. *)
let () =
  let log =
    log_of_lines
      (hello
      @ [
          frame ~seq:501 ~load:2;
          {|{"dir":"out","t_ms":502,"msg":{"jsonrpc":"2.0","method":"stop","params":{"reason":"stopped by user"}}}|};
          frame ~seq:503 ~load:2;
        ])
  in
  let program () =
    ignore (Effects.load_state "state.ss" : int);
    Effects.show_log "[Run] waiting";
    Effects.await ~timeout_ms:100_000 (fun _ -> false)
  in
  expect "a logged stop replays as Stop_requested"
    (match Replay.run log program with
    | _ -> false
    | exception Effects.Stop_requested r -> r = "stopped by user")

(* A daemon that served two clients logs both; the replay follows the program
   (the connection that spoke first) and skips the other's lines, frames
   included. *)
let () =
  let on conn line =
    "{\"conn\":" ^ string_of_int conn ^ ","
    ^ String.sub line 1 (String.length line - 1)
  in
  let ctl_status =
    {|{"dir":"in","t_ms":1,"msg":{"jsonrpc":"2.0","id":1,"method":"status","params":{}}}|}
  in
  let log =
    log_of_lines
      (List.map (on 1) hello
      @ [
          on 2 ctl_status;
          on 2 (frame ~seq:7777 ~load:2);
          on 1 (frame ~seq:502 ~load:2);
        ])
  in
  let first_frame () =
    ignore (Effects.load_state "state.ss" : int);
    Effects.await ~timeout_ms:1000 (fun _ -> true)
  in
  expect "replay follows the program's connection"
    (match Replay.run log first_frame with
    | Effects.Holds m -> m.seq = 502
    | Effects.Timeout -> false)

(* The holder's keep-awake setting (v1.26), on a connection of its own before
   the program's first message, is not the program's: the replay follows the
   program's connection. *)
let () =
  let on conn line =
    "{\"conn\":" ^ string_of_int conn ^ ","
    ^ String.sub line 1 (String.length line - 1)
  in
  let keepawake_set =
    {|{"dir":"in","t_ms":0,"msg":{"jsonrpc":"2.0","id":1,"method":"keepawake.set","params":{"seconds":180,"key":"B"}}}|}
  in
  let log =
    log_of_lines
      ((on 1 keepawake_set :: List.map (on 2) hello)
      @ [ on 2 (frame ~seq:502 ~load:2) ])
  in
  let first_frame () =
    ignore (Effects.load_state "state.ss" : int);
    Effects.await ~timeout_ms:1000 (fun _ -> true)
  in
  expect "replay skips the holder's keep-awake setting"
    (match Replay.run log first_frame with
    | Effects.Holds m -> m.seq = 502
    | Effects.Timeout -> false)

(* v1.29: a run's log as a console session's daemon routes it, hours into the
   daemon's life: the run's connection is not the first, its t_ms and seq are
   far from 0, the holder set the viewport on a connection of its own, and the
   daemon's keep-awake line sits between the run's. The replay follows the run,
   and a wait times out on the log's own clock, 1 s after the frame before it. *)
let () =
  let routed =
    [
      {|{"conn":36,"dir":"in","t_ms":36000000,"msg":{"jsonrpc":"2.0","id":1,"method":"viewport.set","params":{"viewport":"native"}}}|};
      {|{"conn":37,"dir":"in","t_ms":36000001,"msg":{"jsonrpc":"2.0","id":1,"method":"hello","params":{"protocol":1,"client":"gamepilot run","run":{"folder":"/runs/r","checkpoint":"01","record":"frames"}}}}|};
      {|{"conn":37,"dir":"out","t_ms":36000001,"msg":{"jsonrpc":"2.0","id":1,"result":{"protocol":1,"daemon":"gamepilot-daemon/0.1","backend":{"kind":"mgba","game_code":"BPRE","frame_rate":59.7275,"width":240,"height":160,"viewport":{"x":0,"y":0,"w":1,"h":1},"game_size":{"width":240,"height":160}},"probe_kinds":["core.color_stats@1"]}}}|};
      {|{"conn":37,"dir":"in","t_ms":36000002,"msg":{"jsonrpc":"2.0","id":2,"method":"backend.load_state","params":{"path":"state.ss"}}}|};
      {|{"conn":37,"dir":"out","t_ms":36000003,"msg":{"jsonrpc":"2.0","id":2,"result":{"seq":2000000,"load":2}}}|};
      {|{"dir":"daemon","t_ms":36000005,"msg":{"jsonrpc":"2.0","method":"keepawake","params":{"key":"B","idle_ms":180000}}}|};
      {|{"conn":37,"dir":"out","t_ms":36000010,"msg":{"jsonrpc":"2.0","method":"frame","params":{"seq":2000001,"load":2,"t_ms":36000010,"probes":{}}}}|};
      {|{"conn":37,"dir":"out","t_ms":36000600,"msg":{"jsonrpc":"2.0","method":"frame","params":{"seq":2000037,"load":2,"t_ms":36000600,"probes":{}}}}|};
      {|{"conn":37,"dir":"out","t_ms":36001200,"msg":{"jsonrpc":"2.0","method":"frame","params":{"seq":2000073,"load":2,"t_ms":36001200,"probes":{}}}}|};
    ]
  in
  let waited () =
    ignore (Effects.load_state "state.ss" : int);
    let first = Effects.await ~timeout_ms:1000 (fun _ -> true) in
    (first, Effects.await ~timeout_ms:1000 (fun _ -> false))
  in
  expect "a routed run log far from 0 replays on its own clock"
    (match Replay.run (log_of_lines routed) waited with
    | Effects.Holds m, Effects.Timeout -> m.seq = 2_000_001
    | _ -> false)

(* v1.12: a press with sticks shows them when it diverges from the log. *)
let () =
  let log = log_of_lines (hello @ submit_b1) in
  let up = Result.get_ok (Wire.stick 0. 1.) in
  let run () =
    ignore (Effects.load_state "state.ss" : int);
    Effects.submit
      [ Wire.press ~left_stick:up ~hold_ms:500 ~cooldown_ms:0 [ B ] ]
  in
  match Replay.run log run with
  | _ -> failwith "FAILED a stick press replayed as the recorded Up press"
  | exception Replay.Divergence e ->
      print_endline e;
      expect "stick press -> divergence naming the stick"
        (Strings.Contains.substring e "press B left 0,1 hold 500")

(* run_with_backend hands the program the recorded hello's backend: where the
   game picture sat in the frame. *)
let () =
  let log =
    log_of_lines
      (hello
      @ [
          {|{"dir":"out","t_ms":2,"msg":{"jsonrpc":"2.0","method":"frame","params":{"seq":501,"load":2,"t_ms":2,"probes":{}}}}|};
        ])
  in
  let backend =
    Replay.run_with_backend log (fun (b : Wire.backend) ->
        ignore (Effects.load_state "state.ss" : int);
        b)
  in
  expect "run_with_backend: the recorded hello's viewport"
    (backend.kind = "mgba" && backend.viewport.w = 1.
   && backend.game_width = 240)

(* [queue]: the program queues a ZL hold, reads a frame while it runs, then
   queues the next hold before it ends; neither waits for a batch_done, and
   the queued batches' batch_done do not end a later submit. *)
let () =
  let zl ms = [ Wire.press ~hold_ms:ms ~cooldown_ms:0 [ ZL ] ] in
  let submit ~id ~batch ~ms =
    [
      Printf.sprintf
        {|{"dir":"in","t_ms":2,"msg":{"jsonrpc":"2.0","id":%d,"method":"submit","params":{"batch_id":"%s","commands":[{"press":["ZL"],"hold_ms":%d,"cooldown_ms":0}]}}}|}
        id batch ms;
      Printf.sprintf
        {|{"dir":"out","t_ms":2,"msg":{"jsonrpc":"2.0","id":%d,"result":{"batch_id":"%s","start_seq":501}}}|}
        id batch;
    ]
  in
  let log =
    log_of_lines
      (hello
      @ submit ~id:3 ~batch:"b1" ~ms:1000
      @ [ frame ~seq:560 ~load:2 ]
      @ submit ~id:4 ~batch:"b2" ~ms:1000
      @ submit ~id:5 ~batch:"b3" ~ms:100
      @ [
          batch_done ~batch_id:"b1" ~seq:620;
          batch_done ~batch_id:"b2" ~seq:680;
          batch_done ~batch_id:"b3" ~seq:686;
        ])
  in
  let program () =
    ignore (Effects.load_state "state.ss" : int);
    Effects.queue (zl 1000);
    let read = Effects.await ~timeout_ms:1000 (fun m -> m.seq >= 560) in
    Effects.queue (zl 1000);
    let d = Effects.submit (zl 100) in
    (read, d.batch_id)
  in
  expect "queue: read while held, the next queued, a submit ends on its own"
    (match Replay.run log program with
    | Effects.Holds m, "b3" -> m.seq = 560
    | _ -> false)

(* v1.21: recorded gap reaches the program via take_gaps, renew_lease matches
   lease.acquire, and submit_at checks start_at_t_ms. *)
let () =
  let log =
    log_of_lines
      (hello
      @ [
          frame ~seq:501 ~load:2;
          {|{"dir":"out","t_ms":505,"msg":{"jsonrpc":"2.0","method":"gap","params":{"from_seq":502,"to_seq":504,"from_t_ms":501.0,"to_t_ms":505.0}}}|};
          frame ~seq:505 ~load:2;
          {|{"dir":"in","t_ms":506,"msg":{"jsonrpc":"2.0","id":3,"method":"lease.acquire","params":{"owner":"gamepilot-programs/0.1","ttl_ms":60000}}}|};
          {|{"dir":"out","t_ms":506,"msg":{"jsonrpc":"2.0","id":3,"result":{"lease":{"owner":"gamepilot-programs/0.1","client":"gamepilot-programs/0.1","held_ms":506,"ttl_ms":60000}}}}|};
          {|{"dir":"in","t_ms":507,"msg":{"jsonrpc":"2.0","id":4,"method":"submit","params":{"batch_id":"b1","start_at_t_ms":600.5,"commands":[{"press":["A"],"hold_ms":80,"cooldown_ms":100}]}}}|};
          {|{"dir":"out","t_ms":507,"msg":{"jsonrpc":"2.0","id":4,"result":{"batch_id":"b1","start_seq":508}}}|};
          batch_done ~batch_id:"b1" ~seq:610;
        ])
  in
  let program start_at_t_ms () =
    ignore (Effects.load_state "state.ss" : int);
    ignore
      (Effects.await ~timeout_ms:1000 (fun m -> m.seq = 505) : Effects.awaited);
    let gaps = Effects.take_gaps () in
    Effects.renew_lease ~ttl_ms:60000 ();
    let done_ =
      Effects.submit_at ~start_at_t_ms
        [ Wire.press ~hold_ms:80 ~cooldown_ms:100 [ A ] ]
    in
    (gaps, done_.batch_id)
  in
  let gaps, batch_id = Replay.run log (program 600.5) in
  expect "replay delivers recorded gap, renew_lease and submit_at"
    (gaps
     = [
         { Wire.from_seq = 502; to_seq = 504; from_t_ms = 501.; to_t_ms = 505. };
       ]
    && batch_id = "b1");
  match Replay.run log (program 700.0) with
  | _ -> failwith "FAILED replay accepted a different start_at_t_ms"
  | exception Replay.Divergence e ->
      expect "submit_at mismatch -> divergence"
        (Strings.Contains.substring e "start_at_t_ms differs")

(* A wire log replays the same from its file once the file is packed, by its
   plain name and by its packed one; a machine with no gzip has nothing to
   check. *)
let () =
  let lines = hello @ [ frame ~seq:501 ~load:2 ] in
  let path = Filename.concat (Filename.temp_dir "replay" "") "wire.jsonl" in
  Out_channel.with_open_bin path (fun out ->
      Out_channel.output_string out (String.concat "\n" lines ^ "\n"));
  let first_frame () =
    ignore (Effects.load_state "state.ss" : int);
    Effects.await ~timeout_ms:1000 (fun _ -> true)
  in
  let first_seq path =
    Result.map
      (fun log ->
        match Replay.run log first_frame with
        | Effects.Holds m -> m.seq
        | Effects.Timeout -> 0)
      (Replay.log_of_file path)
  in
  let plain = first_seq path in
  let same_packed () =
    Repo_io.Gzip_file.pack path = Ok ()
    && first_seq path = plain
    && first_seq (path ^ Repo_io.Gzip_file.suffix) = plain
  in
  expect "a packed wire log replays as the plain one"
    (plain = Ok 501
    && ((not (Repo_io.Gzip_file.available ())) || same_packed ()))

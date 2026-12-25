(* Effects.Camera_place over a scripted daemon: a map goes up once per
   connection, and a swap of the probe returns at the daemon's answer with the
   old probe's result gone. The daemon sends nothing it is not asked for, so a
   swap that waited for a first result would end in [Disconnected]. *)

open OUnit2
open Matchers

let text = equal_to ~printer:Fun.id

let hello_result =
  {|{"protocol":1,"daemon":"gamepilot-daemon/0.1","backend":{"kind":"switch","game_code":"","frame_rate":60,"width":1920,"height":1080,"viewport":{"x":0,"y":0,"w":1,"h":1},"game_size":{"width":1920,"height":1080}},"probe_kinds":[]}|}

let grey level : Wire.probe_result =
  let mean : Wire.rgb = { r = level; g = level; b = level } in
  Wire.Color_stats { mean; stddev = mean }

let frame seq probes =
  let frame : Wire.frame = { seq; t_ms = float_of_int seq; probes } in
  Session.Message (Wire.Notification (Wire.Frame { load = 0; frame }))

let reply id body =
  Session.Message
    (Wire.Response { id; outcome = Ok (Yojson.Safe.from_string body) })

(* The first subscribe's answer is followed by the old probes' first results; a
   later one's comes after one more frame of theirs. *)
let answers ~subscribes id = function
  | Wire.Hello _ -> [ reply id hello_result ]
  | Wire.Upload_point_map { points; _ } ->
      [ reply id (Printf.sprintf {|{"map":"hash of %s"}|} points) ]
  | Wire.Subscribe _ when subscribes = 1 ->
      [
        reply id {|{"subscribed":["place","other"]}|};
        frame 1 [ ("place", grey 1.); ("other", grey 2.) ];
      ]
  | Wire.Subscribe _ ->
      [ frame 2 [ ("place", grey 3.) ]; reply id {|{"subscribed":["place"]}|} ]
  | _ -> [ reply id {|{"unsubscribed":["place","other"]}|} ]

let scripted () =
  let due = Queue.create () and sent = ref [] and subscribes = ref 0 in
  let send = function
    | Wire.Request { id; call } ->
        sent := Wire.method_name call :: !sent;
        (match call with Wire.Subscribe _ -> incr subscribes | _ -> ());
        List.iter
          (fun event -> Queue.push event due)
          (answers ~subscribes:!subscribes id call)
    | _ -> ()
  in
  let recv () =
    Option.value (Queue.take_opt due) ~default:(Session.Closed "nothing due")
  in
  ({ Session.send; recv; wall_ms = (fun () -> 0.) }, sent)

let probe id =
  Wire.color_stats_probe ~id
    ~box:{ x = 0.; y = 0.; w = 1.; h = 1. }
    ~delivery:Latest

let shown () =
  match Effects.read () with None -> [] | Some m -> List.map fst m.probes

let test_map_goes_up_once _ =
  let transport, sent = scripted () in
  let upload points =
    Effects.Camera_place.upload_map ~points ~descriptors:"d"
  in
  let hashes =
    Session.run transport (fun () ->
        let first = upload "a" in
        let again = upload "a" in
        [ first; again; upload "b" ])
  in
  assert_that hashes
    (elements_are (List.map text [ "hash of a"; "hash of a"; "hash of b" ]));
  assert_that (List.rev !sent)
    (elements_are
       (List.map text
          [ "hello"; "probe.upload_point_map"; "probe.upload_point_map" ]))

let test_swap_does_not_wait _ =
  let transport, _ = scripted () in
  let before, after =
    Session.run transport (fun () ->
        Effects.with_probes
          [ probe "place"; probe "other" ]
          (fun () ->
            let before = shown () in
            Effects.Camera_place.swap [ probe "place" ];
            (before, shown ())))
  in
  assert_that before (elements_are [ text "place"; text "other" ]);
  assert_that after (elements_are [ text "other" ])

let () =
  run_test_tt_main
    ("camera place effects"
    >::: [
           "a map goes up once" >:: test_map_goes_up_once;
           "a swap does not wait and drops the old result"
           >:: test_swap_does_not_wait;
         ])

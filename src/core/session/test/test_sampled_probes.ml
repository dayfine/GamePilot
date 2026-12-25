(* Effects.with_sampled_probes over a scripted daemon that, as the real one,
   answers a request at once but has begun its next picture by then: the slow
   set is on for two pictures, off for three, through races and swaps, and what
   it last read is not taken for a look at the pictures in between. *)

open OUnit2
open Matchers

let hello_result =
  {|{"protocol":1,"daemon":"gamepilot-daemon/0.1","backend":{"kind":"switch","game_code":"","frame_rate":60,"width":1920,"height":1080,"viewport":{"x":0,"y":0,"w":1,"h":1},"game_size":{"width":1920,"height":1080}},"probe_kinds":[]}|}

let black : Wire.rgb = { r = 0.; g = 0.; b = 0. }
let result = Wire.Color_stats { mean = black; stddev = black }

let probe id : Wire.probe_spec =
  let box : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  Wire.color_stats_probe ~id ~box ~delivery:Wire.Every

type daemon = {
  mutable on : string list;
  mutable seq : int;
  mutable calls : string list;  (** latest first *)
  refuses : bool;  (** a subscribe of the slow set *)
  due : Session.event Queue.t;
}

let ids = List.map (fun (p : Wire.probe_spec) -> p.id)

let answer d : Wire.call -> string = function
  | Hello _ -> hello_result
  | Submit { batch_id; _ } ->
      Printf.sprintf {|{"batch_id":%S,"start_seq":1}|} batch_id
  | Cancel | Cancel_then _ -> {|{"released_seq":5}|}
  | Subscribe ps ->
      d.on <- d.on @ ids ps;
      {|{"subscribed":[]}|}
  | Unsubscribe gone ->
      d.on <- List.filter (fun id -> not (List.mem id gone)) d.on;
      {|{"unsubscribed":[]}|}
  | _ -> "{}"

let picture d =
  d.seq <- d.seq + 1;
  let probes = List.map (fun id -> (id, result)) d.on in
  let frame : Wire.frame = { seq = d.seq; t_ms = float_of_int d.seq; probes } in
  Session.Message (Wire.Notification (Wire.Frame { load = 0; frame }))

let is_slow = function Wire.Subscribe ps -> ids ps = [ "slow" ] | _ -> false

(* The picture begun before the request is sent first. *)
let transport d =
  let send = function
    | Wire.Request { id; call } ->
        d.calls <- Wire.method_name call :: d.calls;
        (match call with
        | Unsubscribe [ "slow" ] -> Queue.push (picture d) d.due
        | _ -> ());
        let outcome =
          if d.refuses && is_slow call then
            Error { Wire.code = -32602; message = "no such probe"; data = None }
          else Ok (Yojson.Safe.from_string (answer d call))
        in
        Queue.push (Session.Message (Wire.Response { id; outcome })) d.due
    | _ -> ()
  in
  let recv () =
    match Queue.take_opt d.due with Some e -> e | None -> picture d
  in
  { Session.send; recv; wall_ms = (fun () -> 0.) }

let daemon ?(refuses = false) () =
  { on = []; seq = 0; calls = []; refuses; due = Queue.create () }

let sticks = [ Wire.press ~hold_ms:5000 ~cooldown_ms:0 [ Wire.Up ] ]

(* A mark for each picture [stop] is asked about: x was looked at. *)
let marks = Buffer.create 64

let stop_after n =
  let left = ref n in
  fun m ->
    Buffer.add_char marks
      (if Option.is_some (Effects.probe m "slow") then 'x' else '.');
    decr left;
    !left = 0

let sampled body =
  Effects.with_probes
    [ probe "fast" ]
    (fun () -> Effects.with_sampled_probes ~rest_ms:2. [ probe "slow" ] body)

let marks_of d f =
  Buffer.clear marks;
  Session.run (transport d) f;
  Buffer.contents marks

let race n = ignore (Effects.race sticks ~stop:(stop_after n) : Effects.raced)
let text = equal_to ~printer:Fun.id

let on_and_off _ =
  let d = daemon () in
  assert_that
    (marks_of d (fun () -> sampled (fun () -> race 12)))
    (text "xx...xx...xx")

(* The next race begins where the last one was, with no look of its own. *)
let races_one_after_another _ =
  let d = daemon () in
  let marks =
    marks_of d (fun () ->
        sampled (fun () -> race 4);
        sampled (fun () -> race 6))
  in
  assert_that marks (text "xx...xx...")

let left_on_after _ =
  let d = daemon () in
  ignore
    (marks_of d (fun () ->
         Effects.with_probes
           [ probe "fast" ]
           (fun () ->
             Effects.with_sampled_probes ~rest_ms:2.
               [ probe "slow" ]
               (fun () -> race 1);
             race 4)));
  assert_that (String.concat " " d.on) (text "")

let refused _ =
  let d = daemon ~refuses:true () in
  match marks_of d (fun () -> sampled (fun () -> race 4)) with
  | _ -> assert_failure "a refused set went by"
  | exception Effects.Rpc_error e ->
      assert_that e.message (text "no such probe")

let () =
  run_test_tt_main
    ("sampled probes"
    >::: [
           "on for a look, then off" >:: on_and_off;
           "one race after another" >:: races_one_after_another;
           "none is left on" >:: left_on_after;
           "a refusal reaches the program" >:: refused;
         ])

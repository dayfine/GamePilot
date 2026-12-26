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
  mutable refuses : bool;  (** a subscribe of the slow set *)
  frozen_after : int;  (** pictures; then the capture stands still *)
  mutable wall_ms : float;
  due : Session.event Queue.t;
}

let ids = List.map (fun (p : Wire.probe_spec) -> p.id)

let answer d : Wire.call -> string = function
  | Hello _ -> hello_result
  | Save_frame _ -> {|{"seq":1}|}
  | Submit { batch_id; _ } ->
      Printf.sprintf {|{"batch_id":%S,"start_seq":1}|} batch_id
  | Cancel | Cancel_then _ -> {|{"released_seq":5}|}
  | Subscribe ps ->
      let kept = List.filter (fun id -> not (List.mem id (ids ps))) d.on in
      d.on <- kept @ ids ps;
      let quoted = List.map (Printf.sprintf "%S") (ids ps) in
      Printf.sprintf {|{"subscribed":[%s]}|} (String.concat "," quoted)
  | Unsubscribe gone ->
      d.on <- List.filter (fun id -> not (List.mem id gone)) d.on;
      {|{"unsubscribed":[]}|}
  | _ -> "{}"

(* No case needs so many: a wait that never ends fails here. *)
let most_pictures = 1000

let picture d =
  if d.seq > most_pictures then failwith "waited for ever";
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
    match Queue.take_opt d.due with
    | Some e -> e
    | None when d.seq < d.frozen_after -> picture d
    | None when d.wall_ms > 2. *. Session.capture_stall_ms ->
        failwith "waited on a stalled capture"
    | None ->
        d.wall_ms <- d.wall_ms +. 1000.;
        Session.Idle
  in
  { Session.send; recv; wall_ms = (fun () -> d.wall_ms) }

let daemon ?(refuses = false) ?(frozen_after = max_int) () =
  let due = Queue.create () in
  { on = []; seq = 0; calls = []; refuses; frozen_after; wall_ms = 0.; due }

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

let sampled ?(rest_ms = 2.) ?(set = "slow") body =
  Effects.with_probes
    [ probe "fast" ]
    (fun () -> Effects.with_sampled_probes ~rest_ms [ probe set ] body)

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

(* The sticks change between two looks, which go on as before. *)
let through_a_swap _ =
  let d = daemon () in
  let swap (m : Wire.frame) = m.seq >= 4 in
  let race_swap () =
    ignore
      (Effects.race_swap sticks ~stop:(stop_after 12) ~swap ~then_:(fun _ ->
           sticks)
        : Effects.raced)
  in
  assert_that (marks_of d (fun () -> sampled race_swap)) (text "xx...xx...xx");
  assert_that
    (List.length (List.filter (String.equal "cancel") d.calls))
    (equal_to ~printer:string_of_int 2)

(* Seven pictures off: two in the first race, one between the races (the fast
   probe's first), four in the second. *)
let the_new_rest _ =
  let d = daemon () in
  let marks =
    marks_of d (fun () ->
        sampled (fun () -> race 4);
        sampled ~rest_ms:6. (fun () -> race 6))
  in
  assert_that marks (text "xx......xx")

(* An enclosing call reads the probe on every picture: that goes on. *)
let held_outside _ =
  let d = daemon () in
  let marks =
    marks_of d (fun () ->
        Effects.with_probes
          [ probe "slow" ]
          (fun () -> sampled (fun () -> race 6)))
  in
  assert_that marks (text "xxxxxx")

(* The set is still on when its call ends, and must not take the probe from the
   call after it. *)
let read_always_after _ =
  let d = daemon () in
  let marks =
    marks_of d (fun () ->
        sampled ignore;
        Effects.with_probes [ probe "slow" ] (fun () -> race 6))
  in
  assert_that marks (text "xxxxxx")

let error_of f =
  match f () with
  | _ -> "none"
  | exception Effects.Rpc_error e -> e.message
  | exception Effects.Disconnected why -> why

let errors = equal_to ~printer:(String.concat "; ")
let no_probe = "no such probe"

let refused_again _ =
  let d = daemon ~refuses:true () in
  let attempt () = error_of (fun () -> sampled (fun () -> race 4)) in
  let got = ref [] in
  ignore
    (marks_of d (fun () ->
         let first = attempt () in
         got := [ first; attempt () ]));
  assert_that !got (errors [ no_probe; no_probe ])

let another_after_refused _ =
  let d = daemon ~refuses:true () in
  let read = ref [] in
  let stop (m : Wire.frame) =
    read := List.map fst m.probes;
    true
  in
  ignore
    (marks_of d (fun () ->
         ignore (error_of (fun () -> sampled (fun () -> race 4)) : string);
         sampled ~set:"other" (fun () ->
             ignore (Effects.race sticks ~stop : Effects.raced))));
  assert_that !read (errors [ "fast"; "other" ])

let refused_during_a_save _ =
  let d = daemon ~refuses:true () in
  let kept = ref None in
  let walk () =
    kept := Effects.keep_run_frame "shiny";
    race 4
  in
  let run () =
    marks_of d (fun () ->
        Effects.with_run_folder "run" (fun () -> sampled walk))
  in
  assert_that (error_of run) (text no_probe);
  assert_that
    (Option.map Filename.basename !kept)
    (equal_to (Some "kept-shiny-1.png"))

(* The sticks are let go: a cancel comes before the error. *)
let refused_during_a_race _ =
  let d = daemon ~refuses:true () in
  let run () = marks_of d (fun () -> sampled (fun () -> race 4)) in
  assert_that (error_of run) (text no_probe);
  assert_that (List.rev d.calls)
    (errors
       [ "hello"; "subscribe"; "subscribe"; "submit"; "cancel"; "unsubscribe" ])

(* The second look is asked for on the picture the swap is due on (the first came
   before the race), and refused while the old sticks are held: they are let go,
   and no new ones are sent. *)
let refused_during_a_swap _ =
  let d = daemon () in
  let swap (m : Wire.frame) =
    d.refuses <- true;
    m.seq >= 6
  in
  let then_ _ =
    Effects.save_run_frame "swap.png";
    sticks
  in
  let walk () =
    ignore
      (Effects.race_swap sticks ~stop:(stop_after 12) ~swap ~then_
        : Effects.raced)
  in
  let run () =
    marks_of d (fun () ->
        Effects.with_run_folder "run" (fun () -> sampled walk))
  in
  assert_that (error_of run) (text no_probe);
  assert_that
    (List.filteri (fun i _ -> i < 3) d.calls)
    (errors [ "unsubscribe"; "cancel"; "backend.save_frame" ])

let never (_ : Wire.frame) = false
let wait () = ignore (Effects.await ~timeout_ms:100 never : Effects.awaited)

(* A batch runs on while the program waits with a plain [await], and the second
   look is refused there: the batch is cancelled before the error. *)
let refused_beside_a_batch start _ =
  let d = daemon () in
  let wait_refused () =
    d.refuses <- true;
    wait ()
  in
  let run () = marks_of d (fun () -> sampled (fun () -> start wait_refused)) in
  assert_that (error_of run) (text no_probe);
  assert_that
    (List.filteri (fun i _ -> i < 2) d.calls)
    (errors [ "unsubscribe"; "cancel" ])

let later (m : Wire.frame) = m.seq >= 3

let held_by_race_then wait =
  let then_ _ =
    wait ();
    sticks
  in
  ignore (Effects.race_then sticks ~stop:later ~then_ : Effects.raced)

let between_links wait =
  let link swap =
    ignore
      (Effects.race_to_swap sticks ~stop:never ~swap : Effects.raced_to_swap)
  in
  link later;
  wait ();
  link never

let queued wait =
  Effects.queue sticks;
  wait ()

(* The refusal comes while [with_probes] waits for its first results. *)
let given_back body _ =
  let d = daemon ~refuses:true () in
  let run () = marks_of d body in
  assert_that (error_of run) (text no_probe);
  assert_that d.on (errors [])

let reading () = Effects.with_probes [ probe "reader" ] wait
let reader_in_refused () = sampled reading

let reader_after_refused () =
  Effects.with_sampled_probes ~rest_ms:2. [ probe "slow" ] ignore;
  reading ()

(* The first set is on and would go off after a picture, which never comes. *)
let stalled_going_off _ =
  let d = daemon ~frozen_after:0 () in
  let run () =
    marks_of d (fun () ->
        sampled ignore;
        sampled ~set:"other" (fun () -> race 1))
  in
  assert_that
    (String.starts_with ~prefix:"capture stalled" (error_of run))
    (equal_to true)

(* Waiting for the outer set to go off would never end. *)
let one_set_at_a_time _ =
  let d = daemon () in
  let run () =
    marks_of d (fun () ->
        sampled (fun () -> sampled ~set:"other" (fun () -> race 1)))
  in
  assert_that (error_of run) (text "another sampled set is open")

(* As a refusal of the daemon's, with a batch running. *)
let second_set_beside_a_batch _ =
  let d = daemon () in
  let second () =
    Effects.queue sticks;
    sampled ~set:"other" ignore
  in
  let run () = marks_of d (fun () -> sampled second) in
  assert_that (error_of run) (text "another sampled set is open");
  assert_that (List.mem "cancel" d.calls) (equal_to true)

let () =
  run_test_tt_main
    ("sampled probes"
    >::: [
           "on for a look, then off" >:: on_and_off;
           "one race after another" >:: races_one_after_another;
           "none is left on" >:: left_on_after;
           "through a swap of the sticks" >:: through_a_swap;
           "the same set with another rest" >:: the_new_rest;
           "a probe an enclosing call holds" >:: held_outside;
           "a probe the next call holds" >:: read_always_after;
           "refused, and refused again" >:: refused_again;
           "another set after a refused one" >:: another_after_refused;
           "refused during a save" >:: refused_during_a_save;
           "refused during a race" >:: refused_during_a_race;
           "refused during a swap" >:: refused_during_a_swap;
           "refused while race_then's batch is held"
           >:: refused_beside_a_batch held_by_race_then;
           "refused between two race_to_swap links"
           >:: refused_beside_a_batch between_links;
           "refused beside a queued batch" >:: refused_beside_a_batch queued;
           "with_probes in a refused set" >:: given_back reader_in_refused;
           "with_probes after a refused set" >:: given_back reader_after_refused;
           "a stall while a set goes off" >:: stalled_going_off;
           "one set at a time" >:: one_set_at_a_time;
           "a second set beside a batch" >:: second_set_beside_a_batch;
         ])

(* Session.run and Session.run_with_backend with optional [hello.run] metadata
   (protocol/v1, v1.29). Fake: an in-memory [Session.transport] that records
   the [hello] request the client sends and replies with a fixed backend. *)

open OUnit2
open Matchers

let hello_result =
  {|{"protocol":1,"daemon":"gamepilot-daemon/0.1","backend":{"kind":"switch","game_code":"SV","frame_rate":60,"width":1920,"height":1080,"viewport":{"x":0,"y":0,"w":1,"h":1},"game_size":{"width":1920,"height":1080}},"probe_kinds":[]}|}

let make_transport () =
  let queue = Queue.create ()
  and hello_run = ref None
  and saw_hello = ref false in
  let send : Wire.message -> unit = function
    | Wire.Request { id; call = Wire.Hello { run; _ } } ->
        saw_hello := true;
        hello_run := run;
        let result = Yojson.Safe.from_string hello_result in
        Queue.push
          (Session.Message (Wire.Response { id; outcome = Ok result }))
          queue
    | Wire.Request _ | Wire.Response _ | Wire.Notification _ -> ()
  in
  let recv () =
    Option.value (Queue.take_opt queue) ~default:(Session.Closed "done")
  in
  ({ Session.send; recv; wall_ms = (fun () -> 0.) }, saw_hello, hello_run)

let print_run r = Yojson.Safe.to_string (Wire.Hello_run.to_json r)
let print_run_opt = function None -> "None" | Some r -> "Some " ^ print_run r

let sample_run record : Wire.Hello_run.t =
  {
    folder = "/runs/2026-12-07-console-a-02.31-1";
    checkpoint = "02.31";
    record;
  }

let test_run_default_none _ =
  let transport, saw_hello, hello_run = make_transport () in
  Session.run transport (fun () -> ());
  assert_that !saw_hello (equal_to true);
  assert_that !hello_run (equal_to ~printer:print_run_opt None)

let test_run_sends_metadata _ =
  List.iter
    (fun record ->
      let expected = sample_run record in
      let transport, _, hello_run = make_transport () in
      Session.run ~run:expected transport (fun () -> ());
      assert_that !hello_run (equal_to ~printer:print_run_opt (Some expected)))
    [ Wire.Hello_run.Frames; No_record; On_input ]

let test_run_with_backend_default_none _ =
  let transport, _, hello_run = make_transport () in
  let backend = Session.run_with_backend transport (fun b -> b) in
  assert_that !hello_run (equal_to ~printer:print_run_opt None);
  assert_that backend.kind (equal_to "switch")

let test_run_with_backend_sends_metadata _ =
  let expected = sample_run Wire.Hello_run.Frames in
  let transport, _, hello_run = make_transport () in
  let backend = Session.run_with_backend ~run:expected transport (fun b -> b) in
  assert_that !hello_run (equal_to ~printer:print_run_opt (Some expected));
  assert_that backend.game_code (equal_to "SV")

let () =
  run_test_tt_main
    ("hello_run"
    >::: [
           "Session.run omits hello.run by default" >:: test_run_default_none;
           "Session.run sends hello.run for every record mode"
           >:: test_run_sends_metadata;
           "Session.run_with_backend omits hello.run by default"
           >:: test_run_with_backend_default_none;
           "Session.run_with_backend sends hello.run and returns backend"
           >:: test_run_with_backend_sends_metadata;
         ])

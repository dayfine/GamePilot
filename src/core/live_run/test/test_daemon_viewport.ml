(* Daemon_viewport and Daemon_run.run_live ?run: protocol v1.29 client wiring.
   Pure tests check the request/reply lines directly against the protocol/v1
   golden shapes. Socket tests use an in-process loopback TCP listener on a
   background thread that records one received JSON-RPC request line and sends
   canned reply lines back (portable across POSIX and Windows). *)

open OUnit2
open Matchers

type box = Wire.box = { x : float; y : float; w : float; h : float }
[@@deriving show, test_matcher]

type viewport_setting = Wire.Viewport_setting.t = {
  viewport : box;
  game_width : int;
  game_height : int;
}
[@@deriving show, test_matcher]

let golden_reply =
  {|{"jsonrpc":"2.0","id":1,"result":{"viewport":{"x":0.0,"y":0.0,"w":1.0,"h":1.0},"game_size":{"width":1920,"height":1080}}}|}

let error_reply =
  {|{"jsonrpc":"2.0","id":1,"error":{"code":-32602,"message":"invalid viewport: bogus"}}|}

let stop_notification =
  {|{"jsonrpc":"2.0","method":"stop","params":{"reason":"user"}}|}

let hello_reply =
  {|{"jsonrpc":"2.0","id":1,"result":{"protocol":1,"daemon":"gamepilot-daemon/0.1","backend":{"kind":"switch","game_code":"SV","frame_rate":60,"width":1920,"height":1080,"viewport":{"x":0,"y":0,"w":1,"h":1},"game_size":{"width":1920,"height":1080}},"probe_kinds":[]}}|}

(* Reads bytes from [fd] until '\n' or EOF. *)
let read_line fd =
  let buf = Buffer.create 256 and chunk = Bytes.create 1 in
  let rec loop () =
    match Unix.recv fd chunk 0 1 [] with
    | 0 -> Buffer.contents buf
    | _ ->
        let c = Bytes.get chunk 0 in
        if c = '\n' then Buffer.contents buf
        else (
          Buffer.add_char buf c;
          loop ())
  in
  loop ()

let rec write_all fd s off len =
  if len > 0 then
    let n = Unix.send_substring fd s off len [] in
    write_all fd s (off + n) (len - n)

(* Runs [body port] against a single-connection loopback TCP server that reads
   one request line, writes [replies] (one per line), and returns the received
   request line along with [body]'s result. *)
let with_one_shot_server ~replies body =
  let listen = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  Unix.bind listen (Unix.ADDR_INET (Unix.inet_addr_loopback, 0));
  Unix.listen listen 1;
  let port =
    match Unix.getsockname listen with Unix.ADDR_INET (_, p) -> p | _ -> 0
  in
  let received = ref None in
  let server =
    Thread.create
      (fun () ->
        Fun.protect
          ~finally:(fun () -> Unix.close listen)
          (fun () ->
            let client, _ = Unix.accept listen in
            Fun.protect
              ~finally:(fun () -> Unix.close client)
              (fun () ->
                received := Some (String.trim (read_line client));
                let payload = String.concat "\n" replies ^ "\n" in
                write_all client payload 0 (String.length payload);
                Unix.shutdown client Unix.SHUTDOWN_SEND)))
      ()
  in
  let outcome = body port in
  Thread.join server;
  (!received, outcome)

(* A port bound a moment ago and closed: nothing listens there. *)
let free_port () =
  let fd = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  Unix.bind fd (Unix.ADDR_INET (Unix.inet_addr_loopback, 0));
  let port =
    match Unix.getsockname fd with Unix.ADDR_INET (_, p) -> p | _ -> 0
  in
  Unix.close fd;
  port

let request_is_the_golden _ =
  assert_that
    (Yojson.Safe.from_string (Daemon_viewport.request_line "native"))
    (equal_to ~printer:Yojson.Safe.to_string
       (`Assoc
          [
            ("jsonrpc", `String "2.0");
            ("id", `Int 1);
            ("method", `String "viewport.set");
            ("params", `Assoc [ ("viewport", `String "native") ]);
          ]))

let reply_is_the_setting_in_force _ =
  assert_that
    (Daemon_viewport.setting_of_reply golden_reply)
    (is_ok_and_holds
       (match_viewport_setting
          ~viewport:
            (match_box ~x:(equal_to 0.0) ~y:(equal_to 0.0) ~w:(equal_to 1.0)
               ~h:(equal_to 1.0))
          ~game_width:(equal_to 1920) ~game_height:(equal_to 1080)))

let refusal_names_the_daemons_error _ =
  assert_that
    (Daemon_viewport.setting_of_reply error_reply)
    (is_error_and_holds (equal_to "daemon: invalid viewport: bogus"))

let unexpected_message_is_an_error _ =
  assert_that
    (Daemon_viewport.setting_of_reply stop_notification)
    (is_error_and_holds (equal_to "daemon: unexpected reply"))

let set_round_trip_ok _ =
  let received, result =
    with_one_shot_server ~replies:[ stop_notification; golden_reply ]
      (fun port -> Daemon_viewport.set ~port "native")
  in
  assert_that
    (Option.bind received (fun s -> Result.to_option (Wire.message_of_string s)))
    (is_some_and
       (equal_to
          (Wire.Request
             { id = 1; call = Wire.Viewport_set { viewport = "native" } })));
  assert_that result
    (is_ok_and_holds
       (match_viewport_setting ~viewport:__ ~game_width:(equal_to 1920)
          ~game_height:(equal_to 1080)))

let set_round_trip_error _ =
  let received, result =
    with_one_shot_server ~replies:[ error_reply ] (fun port ->
        Daemon_viewport.set ~port "bogus")
  in
  assert_that
    (Option.bind received (fun s -> Result.to_option (Wire.message_of_string s)))
    (is_some_and
       (equal_to
          (Wire.Request
             { id = 1; call = Wire.Viewport_set { viewport = "bogus" } })));
  assert_that result
    (is_error_and_holds (equal_to "daemon: invalid viewport: bogus"))

let no_daemon_is_an_error _ =
  assert_that (Daemon_viewport.set ~port:(free_port ()) "native") is_error

let hello_run_of_line line =
  match Wire.message_of_string line with
  | Ok (Wire.Request { call = Wire.Hello { run; _ }; _ }) -> Ok run
  | Ok _ -> Error "expected hello request"
  | Error e -> Error e

let run_live_forwards_hello_run _ =
  let expected : Wire.Hello_run.t =
    {
      folder = "/runs/2026-12-07-console-a-02.31-1";
      checkpoint = "02.31";
      record = Wire.Hello_run.Frames;
    }
  in
  let received, outcome =
    with_one_shot_server ~replies:[ hello_reply ] (fun port ->
        Daemon_run.run_live ~run:expected
          ~failed:(fun (f : Daemon_run.failed) -> Error f.reason)
          ~dir:(Filename.get_temp_dir_name ())
          ~port
          (fun b -> Ok b.game_code))
  in
  assert_that outcome (is_ok_and_holds (equal_to "SV"));
  assert_that
    (Option.map hello_run_of_line received)
    (is_some_and (is_ok_and_holds (is_some_and (equal_to expected))))

let run_live_defaults_hello_run_to_none _ =
  let received, outcome =
    with_one_shot_server ~replies:[ hello_reply ] (fun port ->
        Daemon_run.run_live
          ~failed:(fun (f : Daemon_run.failed) -> Error f.reason)
          ~dir:(Filename.get_temp_dir_name ())
          ~port
          (fun b -> Ok b.kind))
  in
  assert_that outcome (is_ok_and_holds (equal_to "switch"));
  assert_that
    (Option.map hello_run_of_line received)
    (is_some_and (is_ok_and_holds is_none))

let () =
  run_test_tt_main
    ("daemon_viewport"
    >::: [
           "the request is viewport.set with the value"
           >:: request_is_the_golden;
           "a reply is the viewport setting in force"
           >:: reply_is_the_setting_in_force;
           "a refusal names the daemon's error"
           >:: refusal_names_the_daemons_error;
           "a non-response line is an error" >:: unexpected_message_is_an_error;
           "set sends viewport.set and decodes an ok reply"
           >:: set_round_trip_ok;
           "set returns the daemon's error on refusal" >:: set_round_trip_error;
           "no daemon on the port is an error" >:: no_daemon_is_an_error;
           "Daemon_run.run_live forwards hello.run over TCP"
           >:: run_live_forwards_hello_run;
           "Daemon_run.run_live omits hello.run by default"
           >:: run_live_defaults_hello_run_to_none;
         ])

(* Daemon_keepawake: the keepawake.set request it sends, the daemon's replies
   it reads (the golden ones from protocol/v1, and a refusal), and a port with
   no daemon. No fakes: the request and replies are plain lines. *)

open OUnit2
open Matchers

type setting = Wire.Keepawake.setting = { seconds : int; key : string }
[@@deriving show, test_matcher]

let nudge = { seconds = 180; key = "RStickNudge" }

let request_is_the_golden _ =
  assert_that
    (Yojson.Safe.from_string (Daemon_keepawake.request_line nudge))
    (equal_to ~printer:Yojson.Safe.to_string
       (`Assoc
          [
            ("jsonrpc", `String "2.0");
            ("id", `Int 1);
            ("method", `String "keepawake.set");
            ( "params",
              `Assoc [ ("seconds", `Int 180); ("key", `String "RStickNudge") ]
            );
          ]))

let reply_is_the_setting_in_force _ =
  assert_that
    (Daemon_keepawake.setting_of_reply
       {|{"jsonrpc":"2.0","id":1,"result":{"seconds":0,"key":"B"}}|})
    (is_ok_and_holds (match_setting ~seconds:(equal_to 0) ~key:(equal_to "B")))

let refusal_names_the_daemons_error _ =
  assert_that
    (Daemon_keepawake.setting_of_reply
       {|{"jsonrpc":"2.0","id":1,"error":{"code":-32602,"message":"not a keep-awake key: Q"}}|})
    (is_error_and_holds (equal_to "daemon: not a keep-awake key: Q"))

(* A port bound a moment ago and closed: nothing listens there. *)
let free_port () =
  let fd = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  Unix.bind fd (Unix.ADDR_INET (Unix.inet_addr_loopback, 0));
  let port =
    match Unix.getsockname fd with Unix.ADDR_INET (_, p) -> p | _ -> 0
  in
  Unix.close fd;
  port

let no_daemon_is_an_error _ =
  assert_that (Daemon_keepawake.set ~port:(free_port ()) nudge) is_error

(* Keepawake_control with no daemon on the console: the toggle is saved and
   the next daemon takes it. *)
let temp_root () =
  let root = Filename.temp_file "keepawake_control_" "" in
  Sys.remove root;
  root

let toggle_without_daemon _ =
  assert_that
    (Result.map snd
       (Keepawake_control.toggle ~root:(temp_root ()) "B" ~owner:"bob" ~on:false
          ()))
    (is_ok_and_holds
       (equal_to ~printer:Keepawake_control.describe_told
          Keepawake_control.No_daemon))

let off_is_zero_seconds _ =
  assert_that
    (Keepawake_control.wire_setting
       { on = false; seconds = 180; key = "RStickNudge" })
    (match_setting ~seconds:(equal_to 0) ~key:(equal_to "RStickNudge"))

let bad_key_refused _ =
  assert_that
    (Keepawake_control.toggle ~root:(temp_root ()) "B" ~owner:"bob" ~on:true
       ~key:"Q" ())
    is_error

let () =
  run_test_tt_main
    ("daemon_keepawake"
    >::: [
           "the request is keepawake.set with the setting"
           >:: request_is_the_golden;
           "a reply is the setting in force" >:: reply_is_the_setting_in_force;
           "a refusal names the daemon's error"
           >:: refusal_names_the_daemons_error;
           "no daemon on the port is an error" >:: no_daemon_is_an_error;
           "a toggle with no daemon is saved for the next"
           >:: toggle_without_daemon;
           "off is 0 seconds on the wire" >:: off_is_zero_seconds;
           "a key the daemon does not press is refused" >:: bad_key_refused;
         ])

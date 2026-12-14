(* Tests Plan_command.outcome: every session/daemon/protocol exception raised
   by a live or replay handler turns into a clean outcome line and exit code 1
   so Attached_run.finish still runs instead of crashing with a backtrace. *)

open OUnit2

let expect_error_line ~prefix handle =
  let line, code = Frlg_series.Plan_command.outcome handle (fun () -> Ok ()) in
  assert_equal ~printer:string_of_int 1 code;
  assert_bool
    (Printf.sprintf "expected %S to start with %S" line prefix)
    (String.starts_with ~prefix line)

let test_stop_requested _ =
  expect_error_line ~prefix:"checkpoint: STOPPED " (fun _ ->
      raise (Effects.Stop_requested "stopped by user"))

let test_rpc_error _ =
  expect_error_line ~prefix:"checkpoint: DAEMON ERROR " (fun _ ->
      raise
        (Effects.Rpc_error
           { code = -32602; message = "bad params"; data = None }))

let test_protocol_error _ =
  expect_error_line ~prefix:"checkpoint: PROTOCOL ERROR " (fun _ ->
      raise (Session.Protocol_error "malformed frame"))

let suite =
  "plan_outcome"
  >::: [
         "stop_requested" >:: test_stop_requested;
         "rpc_error" >:: test_rpc_error;
         "protocol_error" >:: test_protocol_error;
       ]

let () = run_test_tt_main suite

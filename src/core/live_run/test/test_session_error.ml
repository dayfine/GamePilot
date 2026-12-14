(* Tests Session_error.catch: maps all 6 session-boundary exceptions to the
   closed variant and lets unexpected programmer errors propagate uncaught. *)

open OUnit2

let test_maps_all_session_exceptions _ =
  let check expected exn =
    assert_equal (Error expected) (Session_error.catch (fun () -> raise exn))
  in
  let rpc = { Wire.code = -32602; message = "bad"; data = None } in
  check (Disconnected "eof") (Effects.Disconnected "eof");
  check (Stop_requested "user") (Effects.Stop_requested "user");
  check (Rpc_error rpc) (Effects.Rpc_error rpc);
  check (Protocol_error "bad json") (Session.Protocol_error "bad json");
  check
    (Connect_failed (Unix.ECONNREFUSED, "connect"))
    (Unix.Unix_error (Unix.ECONNREFUSED, "connect", ""));
  check (Divergence "line 3") (Replay.Divergence "line 3")

let test_does_not_swallow_bugs _ =
  assert_raises (Invalid_argument "bug") (fun () ->
      ignore (Session_error.catch (fun () -> invalid_arg "bug")))

let test_describe_non_empty _ =
  let cases =
    [
      Session_error.Disconnected "eof";
      Stop_requested "user";
      Rpc_error { code = -1; message = "err"; data = None };
      Protocol_error "bad";
      Connect_failed (Unix.ECONNREFUSED, "connect");
      Divergence "line 1";
    ]
  in
  List.iter
    (fun e ->
      assert_bool "non-empty" (String.length (Session_error.describe e) > 0))
    cases

let suite =
  "session_error"
  >::: [
         "maps_all_session_exceptions" >:: test_maps_all_session_exceptions;
         "does_not_swallow_bugs" >:: test_does_not_swallow_bugs;
         "describe_non_empty" >:: test_describe_non_empty;
       ]

let () = run_test_tt_main suite

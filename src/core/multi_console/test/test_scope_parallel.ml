open OUnit2
module M = Multi_console
module Scope = M.Scope
module Ivar = M.Ivar

let test_with_cancel_completed _ =
  let scope = Scope.create () in
  let outcome = Scope.with_cancel scope (fun () -> 42) in
  assert_equal (Scope.Completed 42) outcome;
  assert_bool "scope stays active" (not (Scope.is_cancelled scope));
  assert_bool "stop_requested is false" (not (Scope.stop_requested scope ()))

let test_with_cancel_already_cancelled _ =
  let scope = Scope.create () in
  Scope.cancel scope ~reason:"stopped early";
  let ran = ref false in
  let outcome =
    Scope.with_cancel scope (fun () ->
        ran := true;
        1)
  in
  assert_equal Scope.Cancelled outcome;
  assert_bool "body did not run" (not !ran);
  assert_equal (Some "stopped early") (Scope.cancel_reason scope);
  assert_bool "stop_requested is true" (Scope.stop_requested scope ())

let test_with_cancel_during_body _ =
  let scope = Scope.create () in
  let outcome =
    Scope.with_cancel scope (fun () ->
        Scope.cancel scope ~reason:"mid-work";
        99)
  in
  assert_equal Scope.Cancelled outcome;
  assert_equal (Some "mid-work") (Scope.cancel_reason scope)

let test_parent_to_child_propagation _ =
  let parent = Scope.create ~id:"parent" () in
  let child = Scope.create ~parent ~id:"child" () in
  let seen = ref None in
  let _unsub = Scope.subscribe child (fun r -> seen := Some r) in
  assert_bool "child initially active" (not (Scope.is_cancelled child));
  Scope.cancel parent ~reason:"user stop";
  assert_bool "child cancelled" (Scope.is_cancelled child);
  assert_equal (Some "user stop") (Scope.cancel_reason child);
  assert_equal (Some "user stop") !seen;
  (* Idempotent: second cancel keeps first reason. *)
  Scope.cancel parent ~reason:"second";
  assert_equal (Some "user stop") (Scope.cancel_reason child);
  (* Creating a child of an already-cancelled parent starts cancelled. *)
  let late_child = Scope.create ~parent () in
  assert_equal (Some "user stop") (Scope.cancel_reason late_child)

let test_with_child_detaches _ =
  let parent = Scope.create () in
  let child_ref = ref None in
  let outcome =
    Scope.with_child parent (fun c ->
        child_ref := Some c;
        "ok")
  in
  assert_equal (Scope.Completed "ok") outcome;
  Scope.cancel parent ~reason:"later";
  match !child_ref with
  | None -> assert_failure "expected child"
  | Some c ->
      assert_bool "detached child stays uncancelled"
        (not (Scope.is_cancelled c))

let test_run_parallel_success _ =
  let slots = [ "host"; "joiner-1"; "joiner-2" ] in
  let res =
    M.run_parallel ~policy:M.Fail_fast ~slots (fun ~scope ~slot ->
        assert_bool "active" (not (Scope.is_cancelled scope));
        Ok (String.uppercase_ascii slot))
  in
  assert_equal
    (Ok [ ("host", "HOST"); ("joiner-1", "JOINER-1"); ("joiner-2", "JOINER-2") ])
    (M.all_ok res);
  assert_equal []
    (M.run_parallel ~policy:M.Wait_all ~slots:[] (fun ~scope:_ ~slot:_ -> Ok ()))

let test_run_parallel_fail_fast_cancels_sibling _ =
  let never_filled = Ivar.create ~name:"gate" () in
  let started = Unix.gettimeofday () in
  let res =
    M.run_parallel ~policy:M.Fail_fast ~slots:[ "fast-fail"; "waiter" ]
      (fun ~scope ~slot ->
        if slot = "fast-fail" then (
          Thread.delay 0.02;
          Error "link dropped")
        else
          match Ivar.await ~scope ~timeout_s:5.0 never_filled with
          | Ok () -> Ok ()
          | Error err -> Error (Scope.describe_wait_error err))
  in
  let elapsed = Unix.gettimeofday () -. started in
  assert_bool
    (Printf.sprintf "fail_fast should cancel quickly, took %.3fs" elapsed)
    (elapsed < 1.0);
  match res with
  | [
   { slot = "fast-fail"; outcome = Error "link dropped" };
   { slot = "waiter"; outcome = Error msg };
  ] ->
      assert_bool
        ("expected cancelled error, got: " ^ msg)
        (String.starts_with ~prefix:"cancelled:" msg)
  | _ -> assert_failure "unexpected fail_fast results"

let test_run_parallel_wait_all_lets_sibling_finish _ =
  let res =
    M.run_parallel ~policy:M.Wait_all ~slots:[ "errored"; "healthy" ]
      (fun ~scope ~slot ->
        if slot = "errored" then Error "missed prompt"
        else (
          Thread.delay 0.04;
          assert_bool "healthy sibling not cancelled"
            (not (Scope.is_cancelled scope));
          Ok "saved"))
  in
  assert_equal
    [
      { M.slot = "errored"; outcome = Error "missed prompt" };
      { M.slot = "healthy"; outcome = Ok "saved" };
    ]
    res;
  match M.all_ok res with
  | Ok _ -> assert_failure "expected Error from all_ok"
  | Error msg -> assert_equal "errored: missed prompt" msg

let test_run_parallel_parent_cancel _ =
  let parent = Scope.create ~id:"run" () in
  let gate = Ivar.create () in
  let canceller =
    Thread.create
      (fun () ->
        Thread.delay 0.03;
        Scope.cancel parent ~reason:"stop button")
      ()
  in
  let res =
    M.run_parallel ~parent ~policy:M.Wait_all ~slots:[ "left"; "right" ]
      (fun ~scope ~slot:_ ->
        match Ivar.await ~scope ~timeout_s:5.0 gate with
        | Ok () -> Ok ()
        | Error err -> Error (Scope.describe_wait_error err))
  in
  Thread.join canceller;
  List.iter
    (fun { M.outcome; _ } ->
      match outcome with
      | Error msg -> assert_equal "cancelled: stop button" msg
      | Ok () -> assert_failure "expected cancellation")
    res

let () =
  run_test_tt_main
    ("scope_and_parallel"
    >::: [
           "with_cancel completed" >:: test_with_cancel_completed;
           "with_cancel already cancelled"
           >:: test_with_cancel_already_cancelled;
           "with_cancel cancelled during body" >:: test_with_cancel_during_body;
           "parent to child propagation" >:: test_parent_to_child_propagation;
           "with_child detaches from parent" >:: test_with_child_detaches;
           "run_parallel success" >:: test_run_parallel_success;
           "run_parallel Fail_fast cancels sibling"
           >:: test_run_parallel_fail_fast_cancels_sibling;
           "run_parallel Wait_all lets sibling finish"
           >:: test_run_parallel_wait_all_lets_sibling_finish;
           "run_parallel parent cancel" >:: test_run_parallel_parent_cancel;
         ])

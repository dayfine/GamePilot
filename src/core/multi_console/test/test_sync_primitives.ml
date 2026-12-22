open OUnit2
module M = Multi_console
module Scope = M.Scope
module Barrier = M.Barrier
module Ivar = M.Ivar
module Mailbox = M.Mailbox

let unwrap_ok = function
  | Ok v -> v
  | Error msg -> assert_failure ("unexpected Error: " ^ msg)

let test_barrier_validation _ =
  assert_bool "empty slots rejected"
    (Result.is_error (Barrier.create ~slots:[] ()));
  assert_bool "duplicate slots rejected"
    (Result.is_error (Barrier.create ~slots:[ "a"; "b"; "a" ] ()))

let test_barrier_rendezvous_and_reuse _ =
  let slots = [ "s0"; "s1"; "s2" ] in
  let barrier = unwrap_ok (Barrier.create ~phase:"sync" ~slots ()) in
  let round_counts = Atomic.make 0 in
  let res =
    M.run_parallel ~policy:M.Fail_fast ~slots (fun ~scope ~slot ->
        let rec loop n =
          if n = 0 then Ok ()
          else
            match Barrier.arrive ~scope ~slot ~timeout_s:2.0 barrier with
            | Error e -> Error (Barrier.describe_error e)
            | Ok () ->
                ignore (Atomic.fetch_and_add round_counts 1);
                loop (n - 1)
        in
        loop 3)
  in
  assert_bool "all rounds passed" (Result.is_ok (M.all_ok res));
  assert_equal 9 (Atomic.get round_counts)

(* Returns once [ready ()] holds, or after [timeout_s]. *)
let wait_until ~timeout_s ready =
  let deadline = Unix.gettimeofday () +. timeout_s in
  while (not (ready ())) && Unix.gettimeofday () < deadline do
    Thread.delay 0.005
  done

(* The late slot arrives only after two renewals, so a slow machine makes the
   test longer, not wrong. *)
let test_barrier_renews_lease_while_waiting _ =
  let slots = [ "early"; "late" ] in
  let barrier =
    unwrap_ok (Barrier.create ~phase:"lobby" ~lease_interval_s:0.015 ~slots ())
  in
  let renewals = Atomic.make 0 in
  let res =
    M.run_parallel ~policy:M.Fail_fast ~slots (fun ~scope ~slot ->
        if slot = "late" then
          wait_until ~timeout_s:10.0 (fun () -> Atomic.get renewals >= 2);
        let renew_lease =
          if slot = "early" then
            Some (fun () -> ignore (Atomic.fetch_and_add renewals 1))
          else None
        in
        Barrier.arrive ~scope ?renew_lease ~slot ~timeout_s:20.0 barrier
        |> Result.map_error Barrier.describe_error)
  in
  assert_bool "barrier succeeded" (Result.is_ok (M.all_ok res));
  assert_bool
    (Printf.sprintf "expected >= 2 lease renewals, got %d" (Atomic.get renewals))
    (Atomic.get renewals >= 2)

let test_barrier_timeout_poisons _ =
  let barrier =
    unwrap_ok (Barrier.create ~phase:"handshake" ~slots:[ "left"; "right" ] ())
  in
  let scope = Scope.create () in
  let r1 = Barrier.arrive ~scope ~slot:"left" ~timeout_s:0.03 barrier in
  assert_equal (Error Barrier.Timeout) r1;
  match Barrier.arrive ~scope ~slot:"right" ~timeout_s:1.0 barrier with
  | Error (Barrier.Poisoned _) -> ()
  | other ->
      assert_failure
        ("expected Poisoned after peer timeout, got "
        ^ Result.fold ~ok:(fun () -> "Ok") ~error:Barrier.describe_error other)

let test_barrier_peer_cancel_unblocks_waiter _ =
  let barrier =
    unwrap_ok (Barrier.create ~phase:"trade" ~slots:[ "left"; "right" ] ())
  in
  let left_scope = Scope.create () in
  let right_scope = Scope.create () in
  let started = Unix.gettimeofday () in
  let left_res = ref None in
  let t_left =
    Thread.create
      (fun () ->
        left_res :=
          Some
            (Barrier.arrive ~scope:left_scope ~slot:"left" ~timeout_s:5.0
               barrier))
      ()
  in
  Thread.delay 0.02;
  Scope.cancel right_scope ~reason:"cable unplugged";
  let right_res =
    Barrier.arrive ~scope:right_scope ~slot:"right" ~timeout_s:5.0 barrier
  in
  Thread.join t_left;
  let elapsed = Unix.gettimeofday () -. started in
  assert_bool "waiter unblocked quickly" (elapsed < 1.0);
  assert_equal (Error (Barrier.Cancelled "cable unplugged")) right_res;
  assert_equal (Some (Error (Barrier.Poisoned "cable unplugged"))) !left_res

let test_barrier_unknown_slot _ =
  let barrier = unwrap_ok (Barrier.create ~slots:[ "left"; "right" ] ()) in
  let scope = Scope.create () in
  assert_equal (Error (Barrier.Unknown_slot "ghost"))
    (Barrier.arrive ~scope ~slot:"ghost" ~timeout_s:0.1 barrier)

let test_ivar_fill_before_await_and_double_fill _ =
  let iv = Ivar.create ~name:"raid_code" () in
  assert_equal None (Ivar.peek iv);
  assert_equal (Ok ()) (Ivar.fill ~summary:Fun.id iv "ABC123");
  assert_equal (Some "ABC123") (Ivar.peek iv);
  assert_bool "double fill returns Error"
    (Result.is_error (Ivar.fill iv "XYZ999"));
  let scope = Scope.create () in
  assert_equal (Ok "ABC123") (Ivar.await ~scope ~timeout_s:1.0 iv)

let test_ivar_await_before_fill _ =
  let iv = Ivar.create ~name:"code" () in
  let res =
    M.run_parallel ~policy:M.Fail_fast ~slots:[ "host"; "joiner-1"; "joiner-2" ]
      (fun ~scope ~slot ->
        if slot = "host" then (
          Thread.delay 0.03;
          Ivar.fill iv "4829" |> Result.map (fun () -> "sent"))
        else
          Ivar.await ~scope ~timeout_s:2.0 iv
          |> Result.map_error Scope.describe_wait_error)
  in
  assert_equal
    (Ok [ ("host", "sent"); ("joiner-1", "4829"); ("joiner-2", "4829") ])
    (M.all_ok res)

let test_ivar_cancel_and_timeout _ =
  let iv = Ivar.create () in
  let scope = Scope.create () in
  assert_equal (Error Scope.Timeout) (Ivar.await ~scope ~timeout_s:0.02 iv);
  let canceller =
    Thread.create
      (fun () ->
        Thread.delay 0.02;
        Scope.cancel scope ~reason:"aborted")
      ()
  in
  let r = Ivar.await ~scope ~timeout_s:2.0 iv in
  Thread.join canceller;
  assert_equal (Error (Scope.Wait_cancelled "aborted")) r

let test_mailbox_fifo_and_blocking_recv _ =
  let mb = Mailbox.create ~name:"offers" () in
  let scope = Scope.create () in
  Mailbox.send mb 1;
  Mailbox.send mb 2;
  Mailbox.send mb 3;
  assert_equal 3 (Mailbox.length mb);
  assert_equal (Some 1) (Mailbox.try_recv mb);
  assert_equal (Ok 2) (Mailbox.recv ~scope ~slot:"right" ~timeout_s:1.0 mb);
  assert_equal (Ok 3) (Mailbox.recv ~scope ~slot:"right" ~timeout_s:1.0 mb);
  assert_equal None (Mailbox.try_recv mb);
  (* Blocking recv wakes on delayed send. *)
  let sender =
    Thread.create
      (fun () ->
        Thread.delay 0.02;
        Mailbox.send mb 4)
      ()
  in
  let r = Mailbox.recv ~scope ~slot:"right" ~timeout_s:2.0 mb in
  Thread.join sender;
  assert_equal (Ok 4) r

let test_mailbox_cancel_and_timeout _ =
  let mb = Mailbox.create () in
  let scope = Scope.create () in
  assert_equal (Error Scope.Timeout) (Mailbox.recv ~scope ~timeout_s:0.02 mb);
  let canceller =
    Thread.create
      (fun () ->
        Thread.delay 0.02;
        Scope.cancel scope ~reason:"done")
      ()
  in
  let r = Mailbox.recv ~scope ~timeout_s:2.0 mb in
  Thread.join canceller;
  assert_equal (Error (Scope.Wait_cancelled "done")) r

let () =
  run_test_tt_main
    ("sync_primitives"
    >::: [
           "barrier validation" >:: test_barrier_validation;
           "barrier rendezvous and reuse" >:: test_barrier_rendezvous_and_reuse;
           "barrier renews lease while waiting"
           >:: test_barrier_renews_lease_while_waiting;
           "barrier timeout poisons" >:: test_barrier_timeout_poisons;
           "barrier peer cancel unblocks waiter"
           >:: test_barrier_peer_cancel_unblocks_waiter;
           "barrier unknown slot" >:: test_barrier_unknown_slot;
           "ivar fill before await and double fill"
           >:: test_ivar_fill_before_await_and_double_fill;
           "ivar await before fill" >:: test_ivar_await_before_fill;
           "ivar cancel and timeout" >:: test_ivar_cancel_and_timeout;
           "mailbox FIFO and blocking recv"
           >:: test_mailbox_fifo_and_blocking_recv;
           "mailbox cancel and timeout" >:: test_mailbox_cancel_and_timeout;
         ])

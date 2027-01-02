(* Multi_hold: canonical-order claim acquisition, reverse-order rollback on
   partial failure, duplicate console rejection, and shared stop propagation. *)

open OUnit2
open Matchers
module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

let make_switch id serial capture : Console_config.console =
  {
    id;
    name = id;
    backend = Switch { serial = Some serial; capture; capture_fourcc = None };
    watch_port = None;
  }

let consoles =
  [
    make_switch "alpha" "/dev/cu.board-alpha" "0";
    make_switch "beta" "/dev/cu.board-beta" "1";
    make_switch "gamma" "/dev/cu.board-gamma" "2";
  ]

let sw serial : Daemon_process.backend =
  Switch
    { serial = Some serial; frames = Capture { device = "0"; fourcc = None } }

let req slot serial : Multi_hold.slot_request = { slot; backend = sw serial }

let temp_root () =
  let root = Filename.temp_file "multi_hold_" "" in
  Sys.remove root;
  root

let test_canonical_order_independent_of_input _ =
  let fwd =
    Multi_hold.canonical_order consoles
      [ req "left" "/dev/cu.board-alpha"; req "right" "/dev/cu.board-gamma" ]
  in
  let rev =
    Multi_hold.canonical_order consoles
      [ req "right" "/dev/cu.board-gamma"; req "left" "/dev/cu.board-alpha" ]
  in
  assert_that (List.map fst fwd) (equal_to [ "alpha"; "gamma" ]);
  assert_that (List.map fst rev) (equal_to [ "alpha"; "gamma" ])

let test_preserves_request_order_and_releases_after _ =
  let root = temp_root () in
  let requests =
    [ req "right" "/dev/cu.board-gamma"; req "left" "/dev/cu.board-alpha" ]
  in
  let res =
    Multi_hold.with_targets ~root ~consoles requests ~kind:R.Run ~id:"run-1"
      ~busy:(fun e -> failwith ("unexpected busy: " ^ e))
      (fun slots ->
        let names = List.map (fun (s : Multi_hold.held_slot) -> s.slot) slots in
        let keys =
          List.map (fun (s : Multi_hold.held_slot) -> s.claim_key) slots
        in
        let alpha = Claim.read ~root "alpha" in
        let gamma = Claim.read ~root "gamma" in
        (names, keys, alpha, gamma))
  in
  match res with
  | Error e -> assert_failure e
  | Ok (names, keys, alpha, gamma) ->
      assert_that names (equal_to [ "right"; "left" ]);
      assert_that keys (equal_to [ Some "gamma"; Some "alpha" ]);
      assert_that alpha
        (matching ~msg:"alpha held"
           (function Claim.Held v -> Some v.holder.id | _ -> None)
           (equal_to "run-1"));
      assert_that gamma
        (matching ~msg:"gamma held"
           (function Claim.Held v -> Some v.holder.id | _ -> None)
           (equal_to "run-1"));
      assert_that (Claim.read ~root "alpha") (equal_to Claim.Free);
      assert_that (Claim.read ~root "gamma") (equal_to Claim.Free)

let test_partial_acquisition_rolls_back_all_held _ =
  let root = temp_root () in
  (* Pre-hold "beta" so acquiring [alpha; beta; gamma] acquires alpha first,
     fails on beta, and must roll back alpha immediately. *)
  match Claim.take ~root "beta" ~kind:R.Run ~id:"other-run" ~owner:"other" with
  | Error e -> assert_failure e
  | Ok beta_held ->
      let res =
        Multi_hold.with_targets ~root ~consoles
          [
            req "s1" "/dev/cu.board-gamma";
            req "s2" "/dev/cu.board-beta";
            req "s3" "/dev/cu.board-alpha";
          ]
          ~kind:R.Run ~id:"run-2"
          ~busy:(fun e -> Error e)
          (fun _ -> Ok ())
      in
      let alpha_after = Claim.read ~root "alpha" in
      let gamma_after = Claim.read ~root "gamma" in
      Claim.release beta_held;
      assert_that res
        (is_ok_and_holds (is_error_and_holds (contains_substring "beta")));
      assert_that alpha_after (equal_to Claim.Free);
      assert_that gamma_after (equal_to Claim.Free)

let test_session_on_console_refuses_and_rolls_back _ =
  let root = temp_root () in
  assert_that
    (Claim.take ~root "beta" ~kind:R.Session ~id:"manual-beta" ~owner:"session")
    (is_ok_and_holds (fun beta_session ->
         let res =
           Fun.protect
             ~finally:(fun () -> Claim.release beta_session)
             (fun () ->
               let out =
                 Multi_hold.with_targets ~root ~consoles
                   [
                     req "s1" "/dev/cu.board-gamma";
                     req "s2" "/dev/cu.board-beta";
                     req "s3" "/dev/cu.board-alpha";
                   ]
                   ~kind:R.Run ~id:"run-multi"
                   ~busy:(fun e -> Error e)
                   (fun _ -> Ok ())
               in
               ( out,
                 Claim.read ~root "alpha",
                 Claim.read ~root "beta",
                 Claim.read ~root "gamma" ))
         in
         let out, alpha_after, beta_after, gamma_after = res in
         assert_that out
           (is_ok_and_holds
              (is_error_and_holds (contains_substring "manual-beta")));
         assert_that alpha_after (equal_to Claim.Free);
         assert_that beta_after
           (matching ~msg:"beta session intact"
              (function Claim.Held v -> Some v.holder.id | _ -> None)
              (equal_to "manual-beta"));
         assert_that gamma_after (equal_to Claim.Free)))

let test_duplicate_console_rejected _ =
  let root = temp_root () in
  let res =
    Multi_hold.with_targets ~root ~consoles
      [ req "left" "/dev/cu.board-alpha"; req "right" "/dev/cu.board-alpha" ]
      ~kind:R.Run ~id:"run-dup"
      ~busy:(fun e -> failwith ("unexpected busy: " ^ e))
      (fun _ -> ())
  in
  assert_that res (is_error_and_holds (contains_substring "duplicate console"))

let test_concurrent_opposite_order_no_deadlock _ =
  let root = temp_root () in
  let r1 =
    [ req "left" "/dev/cu.board-alpha"; req "right" "/dev/cu.board-beta" ]
  in
  let r2 =
    [ req "left" "/dev/cu.board-beta"; req "right" "/dev/cu.board-alpha" ]
  in
  let run_one id reqs =
    let rec retry n =
      match
        Multi_hold.with_targets ~root ~consoles reqs ~kind:R.Run ~id
          ~busy:(fun _ -> `Busy)
          (fun _ ->
            Thread.delay 0.01;
            `Done)
      with
      | Ok `Done -> Ok ()
      | Ok `Busy when n > 0 ->
          Thread.delay 0.005;
          retry (n - 1)
      | Ok `Busy -> Error (id ^ " stayed busy")
      | Error e -> Error e
    in
    retry 200
  in
  let out1 = ref (Error "not run") in
  let out2 = ref (Error "not run") in
  let t1 = Thread.create (fun () -> out1 := run_one "t1" r1) () in
  let t2 = Thread.create (fun () -> out2 := run_one "t2" r2) () in
  Thread.join t1;
  Thread.join t2;
  assert_that !out1 (is_ok_and_holds (equal_to ()));
  assert_that !out2 (is_ok_and_holds (equal_to ()));
  assert_that (Claim.read ~root "alpha") (equal_to Claim.Free);
  assert_that (Claim.read ~root "beta") (equal_to Claim.Free)

let test_stop_propagates_to_all_held_slots _ =
  let root = temp_root () in
  let res =
    Multi_hold.with_targets ~root ~consoles
      [ req "left" "/dev/cu.board-alpha"; req "right" "/dev/cu.board-beta" ]
      ~kind:R.Run ~id:"run-stop"
      ~busy:(fun e -> failwith ("unexpected busy: " ^ e))
      (fun slots ->
        let before = Multi_hold.any_stop_requested slots in
        Multi_hold.ask_all_stop ~owner:"test" slots;
        let after = Multi_hold.any_stop_requested slots in
        let each =
          List.map
            (fun (s : Multi_hold.held_slot) ->
              Daemon_process.stop_asked s.target)
            slots
        in
        (before, after, each))
  in
  match res with
  | Error e -> assert_failure e
  | Ok (before, after, each) ->
      assert_that before (equal_to false);
      assert_that after (equal_to true);
      assert_that each (equal_to [ true; true ])

let session_daemon port : R.daemon =
  {
    pid = Unix.getpid ();
    port;
    watch_port = Some (port + 1);
    watch_token = Some "tok";
    log_dir = "/tmp";
    daemon_mtime = Some 100.0;
  }

(* Stand-in for [Console_hold.default_session_steps] in unit tests: avoids
   spawning real detached [gamepilot console watch] processes when pre-seeded
   sessions are already present in the temporary claim root. *)
let fake_session_steps () : Console_hold.session_steps =
  {
    start_session = (fun ~console:_ -> Error "unexpected start_session");
    wait_for_daemon = (fun ~root:_ _ -> Session_start.Timed_out);
    stop_session = (fun ~root:_ _ ~owner:_ -> Ok ());
    daemon_mtime = (fun () -> Some 100.0);
    lease_holder = (fun ~port:_ -> None);
  }

let with_seeded_sessions ~root keys_ports body =
  let take_one (key, port) =
    match
      Claim.take ~root key ~kind:R.Session ~id:("manual-" ^ key) ~owner:"s"
    with
    | Error e -> Error e
    | Ok held -> (
        match Claim.set_daemon held (Some (session_daemon port)) with
        | Ok () -> Ok held
        | Error e ->
            Claim.release held;
            Error e)
  in
  let rec acquire acc = function
    | [] -> Ok acc
    | entry :: rest -> (
        match take_one entry with
        | Ok held -> acquire (held :: acc) rest
        | Error e ->
            List.iter Claim.release acc;
            Error e)
  in
  assert_that (acquire [] keys_ports)
    (is_ok_and_holds (fun held ->
         Fun.protect ~finally:(fun () -> List.iter Claim.release held) body))

let test_attach_uses_existing_sessions_and_releases_slots _ =
  let root = temp_root () in
  with_seeded_sessions ~root
    [ ("alpha", 47900); ("beta", 47910) ]
    (fun () ->
      let steps = fake_session_steps () in
      let res =
        Multi_hold.with_targets ~root ~consoles ~attach:true ~keep_session:true
          ~session_steps:steps
          [ req "right" "/dev/cu.board-beta"; req "left" "/dev/cu.board-alpha" ]
          ~kind:R.Run ~id:"run-attach"
          ~busy:(fun e -> failwith ("unexpected busy: " ^ e))
          (fun slots ->
            let ports =
              List.map
                (fun (s : Multi_hold.held_slot) ->
                  Option.map
                    (fun (a : Daemon_process.attached) -> a.port)
                    (Daemon_process.target_session s.target))
                slots
            in
            Multi_hold.ask_all_stop ~owner:"test" slots;
            let stopped = Multi_hold.any_stop_requested slots in
            (ports, stopped))
      in
      assert_that res
        (is_ok_and_holds (fun (ports, stopped) ->
             assert_that ports (equal_to [ Some 47910; Some 47900 ]);
             assert_that stopped (equal_to true)));
      assert_that (Run_slot.read ~root "alpha") (equal_to None);
      assert_that (Run_slot.read ~root "beta") (equal_to None))

let test_attach_rolls_back_slot_on_busy_console _ =
  let root = temp_root () in
  with_seeded_sessions ~root
    [ ("alpha", 47900); ("beta", 47910) ]
    (fun () ->
      let beta_acquired =
        Run_slot.acquire ~root "beta" ~kind:Run_slot.Run ~id:"other"
          ~owner:"other" ()
      in
      assert_that beta_acquired
        (is_ok_and_holds (fun beta_slot ->
             let steps = fake_session_steps () in
             let res =
               Fun.protect
                 ~finally:(fun () -> Run_slot.release beta_slot)
                 (fun () ->
                   Multi_hold.with_targets ~root ~consoles ~attach:true
                     ~keep_session:true ~session_steps:steps
                     [
                       req "left" "/dev/cu.board-alpha";
                       req "right" "/dev/cu.board-beta";
                     ]
                     ~kind:R.Run ~id:"run-busy"
                     ~busy:(fun e -> Error e)
                     (fun _ -> Ok ()))
             in
             assert_that res
               (is_ok_and_holds
                  (is_error_and_holds (contains_substring "beta")));
             assert_that (Run_slot.read ~root "alpha") (equal_to None))))

let () =
  run_test_tt_main
    ("multi_hold"
    >::: [
           "canonical order is independent of input order"
           >:: test_canonical_order_independent_of_input;
           "preserves request order and releases claims on exit"
           >:: test_preserves_request_order_and_releases_after;
           "partial acquisition failure rolls back already-taken claims"
           >:: test_partial_acquisition_rolls_back_all_held;
           "held session on one console refuses without stopping it"
           >:: test_session_on_console_refuses_and_rolls_back;
           "duplicate console across slots is rejected"
           >:: test_duplicate_console_rejected;
           "concurrent opposite-order holds do not deadlock"
           >:: test_concurrent_opposite_order_no_deadlock;
           "ask_all_stop marks every held slot as stop-requested"
           >:: test_stop_propagates_to_all_held_slots;
           "attach mode reuses existing watch sessions and releases run slots"
           >:: test_attach_uses_existing_sessions_and_releases_slots;
           "attach mode rolls back partial run slots on conflict"
           >:: test_attach_rolls_back_slot_on_busy_console;
         ])

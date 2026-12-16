open OUnit2
module M = Multi_console
module Coord_log = M.Coord_log
module Scope = M.Scope
module Barrier = M.Barrier
module Ivar = M.Ivar
module Mailbox = M.Mailbox

let unwrap_ok = function
  | Ok v -> v
  | Error msg -> assert_failure ("unexpected Error: " ^ msg)

let sample_events =
  [
    Coord_log.Barrier_arrive { phase = "handshake"; slot = "left"; round = 0 };
    Coord_log.Barrier_arrive { phase = "handshake"; slot = "right"; round = 0 };
    Coord_log.Barrier_release
      { phase = "handshake"; round = 0; slots = [ "left"; "right" ] };
    Coord_log.Barrier_abort
      { phase = "confirm"; round = 1; reason = "timed out" };
    Coord_log.Ivar_fill { name = "raid_code"; value = Some "QW7K9P" };
    Coord_log.Ivar_fill { name = "anon"; value = None };
    Coord_log.Mailbox_send { name = "msgs"; seq = 0; value = Some "ready" };
    Coord_log.Mailbox_recv { name = "msgs"; seq = 0; slot = "joiner-1" };
    Coord_log.Scope_cancel
      {
        scope_id = "joiner-lobby";
        target_slot = Some "joiner-1";
        at_seq = Some 142;
        reason = "raid started";
      };
  ]

let test_memory_and_lines_round_trip _ =
  let clock = ref 1000. in
  let now_ms () =
    let t = !clock in
    clock := t +. 10.;
    t
  in
  let rec_ = Coord_log.create_memory ~now_ms () in
  List.iter (Coord_log.record rec_) sample_events;
  let recorded = Coord_log.entries rec_ in
  assert_equal (List.length sample_events) (List.length recorded);
  let lines = List.map Coord_log.encode_line recorded in
  let decoded = unwrap_ok (Coord_log.read_lines (("" :: lines) @ [ "   " ])) in
  assert_equal recorded decoded

let test_file_round_trip _ =
  let path = Filename.temp_file "coord_log_" ".jsonl" in
  Fun.protect
    ~finally:(fun () -> if Sys.file_exists path then Sys.remove path)
    (fun () ->
      let clock = ref 500. in
      let now_ms () =
        let t = !clock in
        clock := t +. 5.;
        t
      in
      let rec_ = unwrap_ok (Coord_log.create_file ~now_ms path) in
      List.iter (Coord_log.record rec_) sample_events;
      unwrap_ok (Coord_log.close rec_);
      let expected = Coord_log.entries rec_ in
      let loaded = unwrap_ok (Coord_log.read_file path) in
      assert_equal expected loaded)

let test_replayer _ =
  let rec_ = Coord_log.create_memory ~now_ms:(fun () -> 0.) () in
  List.iter (Coord_log.record rec_) sample_events;
  let entries = Coord_log.entries rec_ in
  let rp = Coord_log.create_replayer entries in
  assert_equal (Some 142)
    (Coord_log.cancel_at_seq rp ~scope_id:"joiner-lobby" ~slot:"joiner-1");
  assert_equal None
    (Coord_log.cancel_at_seq rp ~scope_id:"joiner-lobby" ~slot:"joiner-2");
  let rec drain acc =
    match Coord_log.next_entry rp with
    | None -> List.rev acc
    | Some e -> drain (e :: acc)
  in
  assert_equal entries (drain [])

let test_primitives_record_to_log _ =
  let log = Coord_log.create_memory () in
  let scope = Scope.create ~log ~id:"phase-1" () in
  let barrier =
    unwrap_ok (Barrier.create ~log ~phase:"meet" ~slots:[ "host"; "joiner" ] ())
  in
  let iv = Ivar.create ~log ~name:"code" () in
  let mb = Mailbox.create ~log ~name:"chat" () in
  let res =
    M.run_parallel ~parent:scope ~log ~policy:M.Fail_fast
      ~slots:[ "host"; "joiner" ] (fun ~scope ~slot ->
        match Barrier.arrive ~scope ~slot ~timeout_s:2.0 barrier with
        | Error e -> Error (Barrier.describe_error e)
        | Ok () ->
            if slot = "host" then (
              ignore (Ivar.fill ~summary:Fun.id iv "1234");
              Mailbox.send ~summary:Fun.id mb "go";
              Ok ())
            else (
              ignore (Ivar.await ~scope ~timeout_s:2.0 iv);
              ignore (Mailbox.recv ~scope ~slot ~timeout_s:2.0 mb);
              Ok ()))
  in
  assert_bool "parallel succeeded" (Result.is_ok (M.all_ok res));
  Scope.cancel scope ~target_slot:"joiner" ~at_seq:88 ~reason:"done";
  let events = List.map (fun e -> e.Coord_log.event) (Coord_log.entries log) in
  assert_bool "has barrier release"
    (List.exists
       (function
         | Coord_log.Barrier_release { phase = "meet"; _ } -> true | _ -> false)
       events);
  assert_bool "has ivar fill"
    (List.exists
       (function
         | Coord_log.Ivar_fill { name = "code"; value = Some "1234" } -> true
         | _ -> false)
       events);
  assert_bool "has mailbox recv"
    (List.exists
       (function
         | Coord_log.Mailbox_recv { name = "chat"; slot = "joiner"; _ } -> true
         | _ -> false)
       events);
  assert_bool "has scope cancel"
    (List.exists
       (function
         | Coord_log.Scope_cancel { scope_id = "phase-1"; at_seq = Some 88; _ }
           ->
             true
         | _ -> false)
       events)

let test_bad_lines_report_errors _ =
  assert_bool "invalid json"
    (Result.is_error (Coord_log.read_lines [ "{not json" ]));
  assert_bool "unknown kind"
    (Result.is_error
       (Coord_log.read_lines [ {|{"t_ms": 0.0, "kind": "mystery"}|} ]))

let () =
  run_test_tt_main
    ("coord_log"
    >::: [
           "memory and lines round trip" >:: test_memory_and_lines_round_trip;
           "file round trip" >:: test_file_round_trip;
           "replayer" >:: test_replayer;
           "primitives record to log" >:: test_primitives_record_to_log;
           "bad lines report errors" >:: test_bad_lines_report_errors;
         ])

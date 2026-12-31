(* Series_daemons on an attached Switch watch session: pushes viewport.set and
   keepawake.set, connects with protocol v1.29 hello.run (folder, checkpoint,
   record), runs multiple checkpoints on one session daemon without spawning or
   stopping it, restores defaults on exit (best-effort if disconnected), and
   honors Run_slot.request_stop before connecting. Uses an in-process loopback
   TCP listener on a background thread (portable across POSIX and Windows). *)

open OUnit2
open Matchers

let viewport_reply =
  {|{"jsonrpc":"2.0","id":1,"result":{"viewport":{"x":0.0,"y":0.0,"w":1.0,"h":1.0},"game_size":{"width":1920,"height":1080}}}|}

let keepawake_reply =
  {|{"jsonrpc":"2.0","id":1,"result":{"seconds":180,"key":"RStickNudge"}}|}

let hello_reply =
  {|{"jsonrpc":"2.0","id":1,"result":{"protocol":1,"daemon":"gamepilot-daemon/0.1","backend":{"kind":"switch","game_code":"BPE","frame_rate":60,"width":1920,"height":1080,"viewport":{"x":0,"y":0,"w":1,"h":1},"game_size":{"width":1920,"height":1080}},"probe_kinds":[]}}|}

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

let reply_for msg =
  match msg with
  | Wire.Request { call = Wire.Viewport_set _; _ } -> viewport_reply ^ "\n"
  | Wire.Request { call = Wire.Keepawake_set _; _ } -> keepawake_reply ^ "\n"
  | Wire.Request { call = Wire.Hello _; _ } -> hello_reply ^ "\n"
  | _ -> ""

(* Runs a loopback TCP mock session daemon handling exactly [expected_conns]
   sequential connections (viewport.set, keepawake.set, hello, etc.). *)
let with_mock_session ~expected_conns body =
  let listen = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  Unix.bind listen (Unix.ADDR_INET (Unix.inet_addr_loopback, 0));
  Unix.listen listen 8;
  let port =
    match Unix.getsockname listen with Unix.ADDR_INET (_, p) -> p | _ -> 0
  in
  let calls = ref [] in
  let server =
    Thread.create
      (fun () ->
        Fun.protect
          ~finally:(fun () -> Unix.close listen)
          (fun () ->
            for _ = 1 to expected_conns do
              let client, _ = Unix.accept listen in
              Fun.protect
                ~finally:(fun () -> Unix.close client)
                (fun () ->
                  let line = String.trim (read_line client) in
                  match Wire.message_of_string line with
                  | Ok (Wire.Request { call; _ } as msg) ->
                      calls := call :: !calls;
                      let resp = reply_for msg in
                      if resp <> "" then (
                        write_all client resp 0 (String.length resp);
                        Unix.shutdown client Unix.SHUTDOWN_SEND)
                  | _ -> ())
            done))
      ()
  in
  let outcome = body port in
  Thread.join server;
  (List.rev !calls, outcome)

let temp_dir prefix =
  let path = Filename.temp_file prefix "" in
  Sys.remove path;
  Sys.mkdir path 0o755;
  path

let with_attached_target ~port body =
  let root = temp_dir "series_attach_root_" in
  let slot =
    Result.get_ok
      (Run_slot.acquire ~root "console-a" ~kind:Run_slot.Run ~id:"series-1"
         ~owner:"tester" ())
  in
  let backend : Daemon_process.backend =
    Switch
      {
        serial = Some "/dev/cu.board-a";
        frames = Capture { device = "0"; fourcc = None };
      }
  in
  let target =
    Daemon_process.attached
      { slot; port; watch_port = Some 47911; watch_token = Some "tok" }
      backend
  in
  Fun.protect
    ~finally:(fun () -> Run_slot.release slot)
    (fun () -> body ~root target)

let series_info : Series_daemons.series =
  {
    info =
      {
        kind = Checkpoints;
        program = [ ("program", "frlg.mail_glitch") ];
        from_id = "01.01";
        to_id = "01.02";
        backend = "switch";
        options = [];
      };
    mode = "testing";
    checkpoints = [ "01.01"; "01.02" ];
  }

let failed (f : Daemon_run.failed) = Error (f.at, f.reason)

let ending outcome =
  Series_daemons.format_ending ~name:"cp" (Result.map ignore outcome)

let show_record = function
  | Wire.Hello_run.Frames -> "frames"
  | Wire.Hello_run.No_record -> "none"
  | Wire.Hello_run.On_input -> "on_input"

let show_hello_run (r : Wire.Hello_run.t) =
  Printf.sprintf "{folder=%s; checkpoint=%s; record=%s}" r.folder r.checkpoint
    (show_record r.record)

let match_viewport expected : Wire.call matcher =
  matching ~msg:"Viewport_set"
    (function Wire.Viewport_set { viewport } -> Some viewport | _ -> None)
    (equal_to ~printer:Fun.id expected)

let match_keepawake ~seconds ~key : Wire.call matcher =
  matching ~msg:"Keepawake_set"
    (function
      | Wire.Keepawake_set { seconds; key } -> Some (seconds, key) | _ -> None)
    (pair
       (equal_to ~printer:string_of_int seconds)
       (equal_to ~printer:Fun.id key))

let match_hello_run expected : Wire.call matcher =
  matching ~msg:"Hello with run"
    (function Wire.Hello { run = Some r; _ } -> Some r | _ -> None)
    (equal_to ~printer:show_hello_run expected)

let test_single_checkpoint_viewport_keepawake_and_restore _ =
  let runs_dir = temp_dir "series_attach_runs_" in
  let calls, outcome =
    with_mock_session ~expected_conns:5 (fun port ->
        with_attached_target ~port (fun ~root:_ target ->
            let daemons =
              Series_daemons.create_for_runs ~daemon:"/no/such/daemon" ~runs_dir
                ~target ~viewport:(Some "nso-gba")
                ~daemon_flags:[ "--keepawake"; "60" ] ~port:0 ~watch:None
                series_info
            in
            Series_daemons.start_and_run daemons ~runs_dir ~checkpoint:"01.01"
              ~mode:"testing" ~n:1 ~failed ~ending ~banner:"[Run] 01.01"
              (fun ~log:_ _record backend -> Ok backend.game_code)))
  in
  assert_that outcome
    (is_ok_and_holds (fun ((record : Run_record.t), res) ->
         assert_that res (is_ok_and_holds (equal_to ~printer:Fun.id "BPE"));
         let expected_run : Wire.Hello_run.t =
           {
             folder = record.dir;
             checkpoint = "01.01";
             record = Wire.Hello_run.Frames;
           }
         in
         assert_that calls
           (elements_are
              [
                match_viewport "nso-gba";
                match_keepawake ~seconds:60 ~key:"RStickNudge";
                match_hello_run expected_run;
                match_viewport "native";
                match_keepawake ~seconds:180 ~key:"RStickNudge";
              ])))

let test_two_checkpoints_no_record_on_same_session _ =
  let runs_dir = temp_dir "series_attach_two_" in
  (* Native viewport (default) needs no restore call: 2 calls per checkpoint
     (viewport.set "native" + hello) = 4 connections total. *)
  let calls, (r1, r2, code) =
    with_mock_session ~expected_conns:4 (fun port ->
        with_attached_target ~port (fun ~root:_ target ->
            let daemons =
              Series_daemons.create_for_runs ~daemon:"/no/such/daemon" ~runs_dir
                ~target ~viewport:(Some "native")
                ~daemon_flags:[ "--no-record" ] ~port:0 ~watch:None series_info
            in
            let r1 =
              Series_daemons.start_and_run daemons ~runs_dir ~checkpoint:"01.01"
                ~mode:"testing" ~n:1 ~failed ~ending ~banner:"[Run] 01.01"
                (fun ~log:_ _record _backend -> Ok ())
            in
            let r2 =
              Series_daemons.start_and_run daemons ~runs_dir ~checkpoint:"01.02"
                ~mode:"testing" ~n:2 ~failed ~ending ~banner:"[Run] 01.02"
                (fun ~log:_ _record _backend -> Ok ())
            in
            let code =
              Series_daemons.finish_series daemons ~close_game:false
                ~passed:true ()
            in
            (r1, r2, code)))
  in
  assert_that code (equal_to ~printer:string_of_int 0);
  assert_that (r1, r2)
    (pair
       (is_ok_and_holds (fun ((rec1 : Run_record.t), o1) ->
            assert_that o1 (is_ok_and_holds (equal_to ()));
            assert_that r2
              (is_ok_and_holds (fun ((rec2 : Run_record.t), o2) ->
                   assert_that o2 (is_ok_and_holds (equal_to ()));
                   assert_that calls
                     (elements_are
                        [
                          match_viewport "native";
                          match_hello_run
                            {
                              folder = rec1.dir;
                              checkpoint = "01.01";
                              record = Wire.Hello_run.No_record;
                            };
                          match_viewport "native";
                          match_hello_run
                            {
                              folder = rec2.dir;
                              checkpoint = "01.02";
                              record = Wire.Hello_run.No_record;
                            };
                        ])))))
       __)

let test_stop_requested_skips_connecting _ =
  let runs_dir = temp_dir "series_attach_stop_" in
  let calls, outcome =
    with_mock_session ~expected_conns:0 (fun port ->
        with_attached_target ~port (fun ~root target ->
            ignore (Run_slot.request_stop ~root "console-a" ~owner:"user");
            let daemons =
              Series_daemons.create_for_runs ~daemon:"/no/such/daemon" ~runs_dir
                ~target ~viewport:(Some "nso-gba") ~daemon_flags:[] ~port:0
                ~watch:None series_info
            in
            Series_daemons.start_and_run daemons ~runs_dir ~checkpoint:"01.01"
              ~mode:"testing" ~n:1 ~failed ~ending ~banner:"[Run] 01.01"
              (fun ~log:_ _record _backend -> Ok ())))
  in
  assert_that calls is_empty;
  assert_that outcome
    (is_ok_and_holds
       (pair __
          (is_error_and_holds (pair (equal_to ~printer:Fun.id "stop") __))))

let test_restore_best_effort_when_daemon_gone _ =
  let runs_dir = temp_dir "series_attach_drop_" in
  (* Server handles viewport.set "nso-gba" and hello (2 connections), then
     closes its listening socket so restore's viewport.set "native" fails with
     connection refused and must be ignored without raising. *)
  let calls, outcome =
    with_mock_session ~expected_conns:2 (fun port ->
        with_attached_target ~port (fun ~root:_ target ->
            let daemons =
              Series_daemons.create_for_runs ~daemon:"/no/such/daemon" ~runs_dir
                ~target ~viewport:(Some "nso-gba") ~daemon_flags:[] ~port:0
                ~watch:None series_info
            in
            Series_daemons.start_and_run daemons ~runs_dir ~checkpoint:"01.01"
              ~mode:"testing" ~n:1 ~failed ~ending ~banner:"[Run] 01.01"
              (fun ~log:_ _record backend -> Ok backend.game_code)))
  in
  assert_that (List.length calls) (equal_to ~printer:string_of_int 2);
  assert_that outcome
    (is_ok_and_holds
       (pair __ (is_ok_and_holds (equal_to ~printer:Fun.id "BPE"))))

let () =
  run_test_tt_main
    ("series_daemons_attach"
    >::: [
           "single checkpoint pushes viewport, keepawake, hello.run, and \
            restores defaults"
           >:: test_single_checkpoint_viewport_keepawake_and_restore;
           "two checkpoints reuse one session daemon with --no-record"
           >:: test_two_checkpoints_no_record_on_same_session;
           "Run_slot.request_stop stops before connecting"
           >:: test_stop_requested_skips_connecting;
           "default restore is best-effort if daemon disappears"
           >:: test_restore_best_effort_when_daemon_gone;
         ])

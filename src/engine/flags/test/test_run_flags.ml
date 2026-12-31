(* gamepilot run's --options: one KEY=VALUE each, repeatable, collected in the
   order given; the keys are the program's to check (Run_options). *)

let options args () =
  match Run_flags.parse_no_game_flags args with
  | Ok f -> String.concat " " (List.map (fun (k, v) -> k ^ "=" ^ v) f.options)
  | Error e -> "error: " ^ e

let case name input expectation = { Table_test.name; input; expectation }

let () =
  Table_test.run "run_flags"
    [
      case "none" (options []) "";
      case "one"
        (options [ "--options"; "item=master-ball" ])
        "item=master-ball";
      case "repeated, in order, among other flags"
        (options
           [
             "--options";
             "item=master-ball";
             "--from";
             "01";
             "--options";
             "withdraw=50";
           ])
        "item=master-ball withdraw=50";
      case "a value with a comma and an ="
        (options [ "--options"; "name=a,b=c" ])
        "name=a,b=c";
      case "no ="
        (options [ "--options"; "item" ])
        "error: --options item: not KEY=VALUE";
    ];
  let daemon_flags args () =
    match Run_flags.parse_no_game_flags args with
    | Ok f -> String.concat " " f.daemon_flags
    | Error e -> "error: " ^ e
  in
  Table_test.run "run_flags: the daemon's recording"
    [
      case "how often and how wide, passed on"
        (daemon_flags
           [ "--record-every-ms"; "100"; "--record-width"; "1280"; "--record" ])
        "--record-every-ms 100 --record-width 1280 --record";
      case "not a number"
        (daemon_flags [ "--record-every-ms"; "fast" ])
        "error: bad --record-every-ms fast";
    ];
  let parse = Run_flags.parse_no_game_flags in
  let check_bool name ~expected actual =
    Table_test.report name
      (if actual = expected then Ok ()
       else Error (Printf.sprintf "expected %b, got %b" expected actual))
  in
  let check_backend ?(mode = Engine_run.Checkpoint_trials.Testing) name
      ~expected args =
    let actual =
      Result.bind (parse args) (fun f -> Run_flags.daemon_backend f mode)
    in
    Table_test.report name
      (if actual = expected then Ok ()
       else
         let show = function
           | Ok (Live_run.Daemon_process.Mgba { port }) ->
               Printf.sprintf "Ok (Mgba %d)" port
           | Ok (Live_run.Daemon_process.Switch { serial; frames }) ->
               let s = Option.value serial ~default:"none" in
               let fr =
                 match frames with
                 | Capture { device; fourcc = None } -> "Capture " ^ device
                 | Capture { device; fourcc = Some f } ->
                     "Capture " ^ device ^ " " ^ f
                 | Replay v -> "Replay " ^ v
               in
               Printf.sprintf "Ok (Switch serial=%s %s)" s fr
           | Error e -> "Error " ^ e
         in
         Error
           (Printf.sprintf "expected %s, got %s" (show expected) (show actual)))
  in
  let has_watch args =
    Result.value
      (Result.map
         (fun (f : unit Run_flags.flags) -> Option.is_some f.watch)
         (parse args))
      ~default:false
  in
  let switch = [ "--backend"; "switch" ] in
  check_bool "live switch defaults to watch" ~expected:true (has_watch switch);
  check_bool "headless live switch disables watch" ~expected:false
    (has_watch (switch @ [ "--no-watch" ]));
  check_bool "replay defaults to watchless" ~expected:false
    (has_watch (switch @ [ "--replay"; "run.mp4" ]));
  check_bool "preflight defaults to watchless" ~expected:false
    (has_watch (switch @ [ "--preflight" ]));
  check_bool "explicit watch enables the replay page" ~expected:true
    (has_watch (switch @ [ "--replay"; "run.mp4"; "--watch" ]));
  check_bool "close-game default is false" ~expected:false
    (match parse [] with Ok f -> f.close_game | Error _ -> true);
  check_bool "close-game flag sets true" ~expected:true
    (match parse [ "--close-game" ] with
    | Ok f -> f.close_game
    | Error _ -> false);
  check_bool "keep-session default is false" ~expected:false
    (match parse [] with Ok f -> f.keep_session | Error _ -> true);
  check_bool "keep-session flag sets true" ~expected:true
    (match parse [ "--keep-session" ] with
    | Ok f -> f.keep_session
    | Error _ -> false);
  check_backend "close-game rejected on mgba"
    ~expected:(Error "--close-game needs --backend switch") [ "--close-game" ];
  check_backend "close-game accepted on switch capture"
    ~expected:
      (Ok
         (Live_run.Daemon_process.Switch
            {
              serial = Some "/dev/ttyUSB0";
              frames = Capture { device = "/dev/video0"; fourcc = None };
            }))
    [
      "--backend";
      "switch";
      "--serial";
      "/dev/ttyUSB0";
      "--capture";
      "/dev/video0";
      "--close-game";
    ];
  check_backend "capture-fourcc accepted on switch capture"
    ~expected:
      (Ok
         (Live_run.Daemon_process.Switch
            {
              serial = Some "/dev/ttyUSB0";
              frames = Capture { device = "/dev/video0"; fourcc = Some "YUYV" };
            }))
    [
      "--backend";
      "switch";
      "--serial";
      "/dev/ttyUSB0";
      "--capture";
      "/dev/video0";
      "--capture-fourcc";
      "YUYV";
    ];
  check_backend "capture-fourcc rejected without --capture"
    ~expected:(Error "--capture-fourcc needs --capture")
    [ "--backend"; "switch"; "--replay"; "run.mp4"; "--capture-fourcc"; "YUYV" ];
  check_backend "capture-fourcc rejected when invalid"
    ~expected:(Error "bad --capture-fourcc MJPGX")
    [
      "--backend";
      "switch";
      "--serial";
      "/dev/ttyUSB0";
      "--capture";
      "/dev/video0";
      "--capture-fourcc";
      "MJPGX";
    ];
  check_backend "close-game accepted on switch replay"
    ~expected:
      (Ok
         (Live_run.Daemon_process.Switch
            { serial = None; frames = Replay "run.mp4" }))
    [ "--backend"; "switch"; "--replay"; "run.mp4"; "--close-game" ];
  check_backend ~mode:Engine_run.Checkpoint_trials.Verification
    "verification accepted on switch capture"
    ~expected:
      (Ok
         (Live_run.Daemon_process.Switch
            {
              serial = Some "/dev/ttyUSB0";
              frames = Capture { device = "/dev/video0"; fourcc = None };
            }))
    [
      "--backend";
      "switch";
      "--serial";
      "/dev/ttyUSB0";
      "--capture";
      "/dev/video0";
    ];
  check_backend ~mode:Engine_run.Checkpoint_trials.Verification
    "verification rejected on switch replay"
    ~expected:(Error "--replay runs only --mode testing")
    [ "--backend"; "switch"; "--replay"; "run.mp4" ];
  let check_eq name ~expected actual =
    Table_test.report name
      (if actual = expected then Ok () else Error "value did not match expected")
  in
  let whole_check args =
    Result.bind (parse args) (Run_flags.require_whole_checkpoint ~game:"SV")
  in
  check_eq "require_whole_checkpoint defaults to testing"
    ~expected:(Ok Engine_run.Checkpoint_trials.Testing)
    (whole_check [ "--backend"; "switch" ]);
  check_eq "require_whole_checkpoint accepts verification"
    ~expected:(Ok Engine_run.Checkpoint_trials.Verification)
    (whole_check [ "--mode"; "verification"; "--backend"; "switch" ]);
  check_eq "require_whole_checkpoint rejects preflight and event flags"
    ~expected:
      (Error "SV runs whole checkpoints only: no --preflight, --from-event")
    (whole_check [ "--preflight"; "--from-event"; "e1" ]);
  let testing_check args =
    Result.bind (parse args) (Run_flags.require_testing_only ~game:"BDSP")
  in
  check_eq "require_testing_only accepts testing flags" ~expected:(Ok ())
    (testing_check [ "--mode"; "testing"; "--backend"; "switch" ]);
  check_eq "require_testing_only rejects verification and preflight"
    ~expected:
      (Error
         "BDSP runs whole checkpoints in testing mode only: no --mode, \
          --preflight")
    (testing_check [ "--mode"; "verification"; "--preflight" ]);
  check_eq "require_switch accepts Switch backend" ~expected:(Ok ())
    (Run_flags.require_switch ~game:"PLZA"
       (Live_run.Daemon_process.Switch
          { serial = None; frames = Replay "run.mp4" }));
  check_eq "require_switch rejects mGBA backend"
    ~expected:(Error "PLZA runs on the Switch only: --backend switch")
    (Run_flags.require_switch ~game:"PLZA"
       (Live_run.Daemon_process.Mgba { port = 47810 }));
  let f =
    Result.get_ok (parse [ "--backend"; "switch"; "--replay"; "run.mp4" ])
  in
  let opts = Result.get_ok (Run_options.check [] []) in
  check_eq "run_info builds Checkpoints info by default"
    ~expected:
      {
        Run_record.kind = Checkpoints;
        program = [ ("game", "bdsp") ];
        from_id = "01";
        to_id = "02";
        backend = "switch";
        options = [];
      }
    (Run_flags.run_info
       ~program:[ ("game", "bdsp") ]
       ~from_id:"01" ~to_id:"02" ~options:opts f);
  check_eq "retries default is None" ~expected:(Ok None)
    (Result.map (fun (f : unit Run_flags.flags) -> f.retries) (parse []));
  check_eq "retries parses non-negative int" ~expected:(Ok (Some 2))
    (Result.map
       (fun (f : unit Run_flags.flags) -> f.retries)
       (parse [ "--retries"; "2" ]));
  check_eq "retries rejects negative int" ~expected:(Error "bad --retries -1")
    (Result.map
       (fun (f : unit Run_flags.flags) -> f.retries)
       (parse [ "--retries"; "-1" ]));
  Table_test.finish ()

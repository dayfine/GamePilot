(* Ui_api, External_runs, and Http_router: pure JSON encoding, argv
   construction, ps parsing, and HTTP route contract tests (no sockets). *)

open OUnit2
open Matchers
open Ui_hub

(* Re-declared so [ppx_test_matcher] derives [match_entry]: a field added to
   [Run_history.entry] stops this file compiling until each use says what it
   expects of it. *)
type entry = Run_history.entry = {
  run : string;
  kind : string;
  game : string;
  game_name : string;
  program : string;
  program_name : string;
  group : string;
  checkpoint : string;
  from : string;
  to_ : string;
  backend : string;
  mode : string;
  result : string;
  at : string;
  reason : string;
  started_ms : int;
  ended_ms : int;
  recorded : bool;
}
[@@deriving test_matcher]

let quoted = Printf.sprintf "%S"

let sample_console : Console_config.console =
  {
    id = "console-a";
    name = "Console A";
    backend =
      Switch
        {
          serial = Some "/dev/cu.usbserial-1";
          capture = "0";
          capture_fourcc = None;
        };
    watch_port = None;
  }

let build_run ?(console = sample_console) ?runs_dir json () =
  match Ui_api.decode_launch (Yojson.Safe.from_string json) with
  | Error e -> "decode error: " ^ e
  | Ok req -> (
      match
        Ui_api.build_run_argv ~gamepilot:"gamepilot" ?runs_dir ~console req
      with
      | Ok argv -> String.concat " " argv
      | Error e -> "build error: " ^ e)

let programs_has_supplies () =
  match Ui_api.programs_json () with
  | `Assoc [ ("programs", `List items) ] ->
      let has =
        List.exists
          (function
            | `Assoc fields ->
                List.assoc_opt "id" fields = Some (`String "frlg.supplies")
            | _ -> false)
          items
      in
      Ok has
  | _ -> Error "bad shape"

let with_temp_router f =
  let dir = Filename.temp_file "ui_hub_test_" "" in
  Sys.remove dir;
  let path = Filename.concat dir "consoles.json" in
  let mgr = Run_manager.create ~config_path:path ~runs_dir:dir () in
  let res = f mgr in
  if Sys.file_exists path then Sys.remove path;
  if Sys.file_exists dir then Sys.rmdir dir;
  res

let router_console_roundtrip () =
  with_temp_router (fun mgr ->
      let c1, _, _ = Http_router.route mgr "GET" "/" "" in
      let c_css, _, _ = Http_router.route mgr "GET" "/style.css" "" in
      let c_js, _, _ = Http_router.route mgr "GET" "/app.js" "" in
      let c2, _, _ =
        Http_router.route mgr "POST" "/api/consoles"
          {|{"id":"mgba","name":"Local mGBA","backend":"mgba","mgba_port":47810}|}
      in
      let c3, _, body = Http_router.route mgr "GET" "/api/consoles" "" in
      let has_mgba =
        match Yojson.Safe.from_string body with
        | `Assoc fs -> (
            match List.assoc_opt "consoles" fs with
            | Some (`List [ _ ]) -> true
            | _ -> false)
        | _ -> false
      in
      ([ c1; c_css; c_js; c2; c3 ], has_mgba))

let router_error_codes () =
  with_temp_router (fun mgr ->
      let c_bad_json, _, _ =
        Http_router.route mgr "POST" "/api/consoles" "{bad"
      in
      let c_missing_console, _, _ =
        Http_router.route mgr "POST" "/api/runs"
          {|{"console":"nope","program":"frlg.supplies"}|}
      in
      let c_missing_stop, _, _ =
        Http_router.route mgr "POST" "/api/runs/run-99/stop" ""
      in
      let c_404, _, _ = Http_router.route mgr "GET" "/no-such-route" "" in
      [ c_bad_json; c_missing_console; c_missing_stop; c_404 ])

let write_file path content =
  Out_channel.with_open_text path (fun oc -> output_string oc content)

let rec rm_rf path =
  if Sys.file_exists path then
    if Sys.is_directory path then (
      Array.iter
        (fun name -> rm_rf (Filename.concat path name))
        (Sys.readdir path);
      Sys.rmdir path)
    else Sys.remove path

let test_parse_tsv _ =
  let tsv =
    "time\trun\tcheckpoint\tmode\tresult\tat\treason\n\
     2026-11-26T01:00:00\trun-1\t01.02-platform-to-plaza\ttesting\tpass\t\t\n\
     2026-11-26T02:00:00\trun-2\tbdsp.underground\trun\tfail\t#1\tbad fade\n"
  in
  assert_that
    (Run_history.parse_tsv ~limit:2 tsv)
    (elements_are
       [
         (* the newest *)
         match_entry ~run:__ ~kind:__
           ~game:(equal_to ~printer:quoted "bdsp")
           ~game_name:__ ~program:__ ~program_name:__ ~group:__
           ~checkpoint:(equal_to ~printer:quoted "bdsp.underground")
           ~from:__ ~to_:__ ~backend:__ ~mode:__
           ~result:(equal_to ~printer:quoted "fail")
           ~at:__ ~reason:__ ~started_ms:__ ~ended_ms:__ ~recorded:__;
         (* the older *)
         match_entry ~run:__ ~kind:__
           ~game:(equal_to ~printer:quoted "plza")
           ~game_name:__ ~program:__ ~program_name:__ ~group:__
           ~checkpoint:(equal_to ~printer:quoted "01.02-platform-to-plaza")
           ~from:__ ~to_:__ ~backend:__ ~mode:__
           ~result:(equal_to ~printer:quoted "pass")
           ~at:__ ~reason:__ ~started_ms:__ ~ended_ms:__ ~recorded:__;
       ])

(* A run with only a daemon.json: no game or program, its checkpoint as its
   range. *)
let merged_daemon_entry =
  match_entry
    ~run:(equal_to ~printer:quoted "2026-11-26-02.99-unknown-testing-1")
    ~kind:__
    ~game:(equal_to ~printer:quoted "")
    ~game_name:__
    ~program:(equal_to ~printer:quoted "")
    ~program_name:__ ~group:__ ~checkpoint:__
    ~from:(equal_to ~printer:quoted "02.99-unknown")
    ~to_:(equal_to ~printer:quoted "02.99-unknown")
    ~backend:(equal_to ~printer:quoted "mgba")
    ~mode:__ ~result:__ ~at:__ ~reason:__ ~started_ms:__ ~ended_ms:__
    ~recorded:(equal_to ~printer:string_of_bool false)

(* A run with a run.json and recorded frames. *)
let merged_full_entry =
  match_entry
    ~run:(equal_to ~printer:quoted "2026-11-26-su-01-testing-1")
    ~kind:__
    ~game:(equal_to ~printer:quoted "frlg")
    ~game_name:__
    ~program:(equal_to ~printer:quoted "frlg.supplies")
    ~program_name:__ ~group:__ ~checkpoint:__
    ~from:(equal_to ~printer:quoted "01-mail-and-repels")
    ~to_:(equal_to ~printer:quoted "02-battle-medicine")
    ~backend:(equal_to ~printer:quoted "switch")
    ~mode:__ ~result:__ ~at:__ ~reason:__ ~started_ms:__ ~ended_ms:__
    ~recorded:(equal_to ~printer:string_of_bool true)

let test_run_history_merge _ =
  let dir = Filename.temp_file "ui_hub_hist_" "" in
  Sys.remove dir;
  Unix.mkdir dir 0o755;
  let r1 = Filename.concat dir "2026-11-26-su-01-testing-1" in
  let r2 = Filename.concat dir "2026-11-26-02.99-unknown-testing-1" in
  Unix.mkdir r1 0o755;
  Unix.mkdir (Filename.concat r1 "frames") 0o755;
  Unix.mkdir r2 0o755;
  write_file
    (Filename.concat dir "RESULTS.tsv")
    "time\trun\tcheckpoint\tmode\tresult\tat\treason\n\
     2026-11-26T10:00:00\t2026-11-26-su-01-testing-1\tsu-01\ttesting\tpass\t\t\n\
     2026-11-26T11:00:00\t2026-11-26-02.99-unknown-testing-1\t02.99-unknown\ttesting\tfail\t#2\tbad \
     fade\n";
  write_file
    (Filename.concat r1 "run.json")
    {|{"game":"frlg","game_name":"Pokemon FireRed / LeafGreen","program":"frlg.supplies","program_name":"Supplies","group":"Farming","from":"01-mail-and-repels","to":"02-battle-medicine","checkpoint":"01-mail-and-repels","backend":"switch","mode":"testing","result":"pass","started_ms":1700000000000,"ended_ms":1700000060000}|};
  write_file (Filename.concat (Filename.concat r1 "frames") "index.jsonl") "";
  write_file
    (Filename.concat r2 "daemon.json")
    {|{"backend":"mgba","clock_zero_unix_ms":1700000100000}|};
  let entries = Run_history.load ~runs_dir:dir () in
  let json = Run_history.to_json ~runs_dir:dir entries in
  rm_rf dir;
  let watch_hub_port =
    match json with
    | `Assoc fs -> List.assoc_opt "watch_hub_port" fs
    | _ -> None
  in
  assert_that watch_hub_port
    (is_some_and
       (equal_to ~printer:Yojson.Safe.to_string
          ~msg:"run_history to_json includes watch_hub_port"
          (`Int Run_history.watch_hub_port)));
  assert_that entries (elements_are [ merged_daemon_entry; merged_full_entry ])

(* A series row: the series' own run id and range, its focus the failed
   checkpoint, recorded from a child run. *)
let series_entry =
  match_entry
    ~run:(equal_to ~printer:quoted "2026-11-26-su-01-su-02-42")
    ~kind:(equal_to ~printer:quoted "series")
    ~game:(equal_to ~printer:quoted "frlg")
    ~game_name:__
    ~program:(equal_to ~printer:quoted "frlg.supplies")
    ~program_name:__ ~group:__
    ~checkpoint:(equal_to ~printer:quoted "02-battle-medicine")
    ~from:(equal_to ~printer:quoted "01-mail-and-repels")
    ~to_:(equal_to ~printer:quoted "02-battle-medicine")
    ~backend:__ ~mode:__
    ~result:(equal_to ~printer:quoted "fail")
    ~at:(equal_to ~printer:quoted "#3 mart")
    ~reason:(equal_to ~printer:quoted "menu timed out")
    ~started_ms:__ ~ended_ms:__
    ~recorded:(equal_to ~printer:string_of_bool true)

(* A standalone run outside the series, left intact. *)
let solo_entry =
  match_entry
    ~run:(equal_to ~printer:quoted "2026-11-26-bdsp.underground-run-1")
    ~kind:(equal_to ~printer:quoted "checkpoints")
    ~game:__ ~game_name:__ ~program:__ ~program_name:__ ~group:__ ~checkpoint:__
    ~from:__ ~to_:__ ~backend:__ ~mode:__ ~result:__ ~at:__ ~reason:__
    ~started_ms:__ ~ended_ms:__ ~recorded:__

let test_run_history_series _ =
  let dir = Filename.temp_file "ui_hub_series_" "" in
  Sys.remove dir;
  Unix.mkdir dir 0o755;
  let watch_dir = Filename.concat dir ".watch" in
  let series_dir = Filename.concat watch_dir "series" in
  Unix.mkdir watch_dir 0o755;
  Unix.mkdir series_dir 0o755;
  let c1 = Filename.concat dir "2026-11-26-su-01-testing-1" in
  let c2 = Filename.concat dir "2026-11-26-su-02-testing-1" in
  let solo = Filename.concat dir "2026-11-26-bdsp.underground-run-1" in
  Unix.mkdir c1 0o755;
  Unix.mkdir (Filename.concat c1 "frames") 0o755;
  Unix.mkdir c2 0o755;
  Unix.mkdir solo 0o755;
  write_file (Filename.concat (Filename.concat c1 "frames") "index.jsonl") "";
  write_file
    (Filename.concat solo "run.json")
    {|{"game":"bdsp","program":"bdsp.underground","checkpoint":"bdsp.underground","backend":"switch","mode":"run","result":"pass","started_ms":1700000000000,"ended_ms":1700000010000}|};
  write_file
    (Filename.concat dir "RESULTS.tsv")
    "time\trun\tcheckpoint\tmode\tresult\tat\treason\n\
     2026-11-26T10:00:00\t2026-11-26-su-01-testing-1\tsu-01\ttesting\tpass\t\t\n\
     2026-11-26T10:05:00\t2026-11-26-su-02-testing-1\tsu-02\ttesting\tfail\t#3 \
     mart\tmenu timed out\n\
     2026-11-26T10:06:00\t2026-11-26-su-02-testing-tsv-only\tsu-02\ttesting\tfail\t#4\ttsv \
     child\n";
  write_file
    (Filename.concat series_dir "2026-11-26-su-01-su-02-42.json")
    {|{"series":"2026-11-26-su-01-su-02-42","pid":42,"game":"frlg","game_name":"Pokemon FireRed / LeafGreen","program":"frlg.supplies","program_name":"Supplies","group":"Farming","from":"01-mail-and-repels","to":"02-battle-medicine","mode":"testing","backend":"switch","started_ms":1700000200000,"ended_ms":1700000260000,"result":"fail","checkpoints":[{"id":"01-mail-and-repels","state":"passed","runs":[{"run":"2026-11-26-su-01-testing-1","result":"pass"}]},{"id":"02-battle-medicine","state":"failed","runs":[{"run":"2026-11-26-su-02-testing-1","result":"fail","at":"#3 mart","reason":"menu timed out"},{"run":"2026-11-26-su-02-testing-tsv-only","result":"fail","at":"#4","reason":"tsv child"}]}]}|};
  let entries = Run_history.load ~runs_dir:dir () in
  rm_rf dir;
  (* The series collapses its child runs into one row. *)
  assert_that entries (elements_are [ series_entry; solo_entry ])

let test_programs_json _ =
  assert_that (programs_has_supplies ())
    (is_ok_and_holds (equal_to ~printer:string_of_bool true))

let build_run_case name ?console ?runs_dir json expected =
  name >:: fun _ ->
  assert_that
    (build_run ?console ?runs_dir json ())
    (equal_to ~printer:quoted expected)

(* frlg.supplies' 02-battle-medicine options, at their defaults when the request leaves
   them out. *)
let medicine_defaults =
  " --options full-restore=20 --options max-potion=20 --options revive=20 \
   --options full-heal=20"

let build_run_cases =
  [
    build_run_case "default mode uses --mode testing for checkpoints"
      {|{"console":"console-a","program":"frlg.supplies","from":"01-mail-and-repels","to":"01-mail-and-repels","mode":"default","options":{"retro-mail":"20","super-repel":"0"}}|}
      ("gamepilot run frlg.supplies --backend switch --capture 0 --serial \
        /dev/cu.usbserial-1 --from 01-mail-and-repels --to 01-mail-and-repels \
        --mode testing --watch --options retro-mail=20 --options super-repel=0"
     ^ medicine_defaults);
    build_run_case "explicit verification mode passes --mode"
      {|{"console":"console-a","program":"frlg.supplies","from":"01-mail-and-repels","to":"01-mail-and-repels","mode":"verification","options":{"retro-mail":"20","super-repel":"0"}}|}
      ("gamepilot run frlg.supplies --backend switch --capture 0 --serial \
        /dev/cu.usbserial-1 --from 01-mail-and-repels --to 01-mail-and-repels \
        --mode verification --watch --options retro-mail=20 --options \
        super-repel=0" ^ medicine_defaults);
    build_run_case "for preflight omits --watch"
      {|{"console":"console-a","program":"frlg.supplies","from":"01-mail-and-repels","preflight":true}|}
      ("gamepilot run frlg.supplies --backend switch --capture 0 --serial \
        /dev/cu.usbserial-1 --preflight --from 01-mail-and-repels --options \
        retro-mail=100 --options super-repel=5" ^ medicine_defaults);
    build_run_case "includes console capture_fourcc when configured"
      ~console:
        {
          sample_console with
          backend =
            Switch
              {
                serial = Some "/dev/cu.usbserial-1";
                capture = "/dev/video0";
                capture_fourcc = Some "YUYV";
              };
        }
      {|{"console":"console-a","program":"frlg.supplies","from":"01-mail-and-repels","to":"01-mail-and-repels","options":{"retro-mail":"20","super-repel":"0"}}|}
      ("gamepilot run frlg.supplies --backend switch --capture /dev/video0 \
        --capture-fourcc YUYV --serial /dev/cu.usbserial-1 --from \
        01-mail-and-repels --to 01-mail-and-repels --mode testing --watch \
        --options retro-mail=20 --options super-repel=0" ^ medicine_defaults);
    build_run_case "includes console watch_port when configured"
      ~console:{ sample_console with watch_port = Some 47910 }
      {|{"console":"console-a","program":"frlg.supplies","from":"01-mail-and-repels","to":"01-mail-and-repels","options":{"retro-mail":"20","super-repel":"0"}}|}
      ("gamepilot run frlg.supplies --backend switch --capture 0 --serial \
        /dev/cu.usbserial-1 --from 01-mail-and-repels --to 01-mail-and-repels \
        --mode testing --watch --watch-port 47910 --options retro-mail=20 \
        --options super-repel=0" ^ medicine_defaults);
    build_run_case "includes --runs-dir when configured"
      ~runs_dir:"/var/lib/gamepilot/runs"
      {|{"console":"console-a","program":"frlg.supplies","from":"01-mail-and-repels","to":"01-mail-and-repels","options":{"retro-mail":"20","super-repel":"0"}}|}
      ("gamepilot run frlg.supplies --backend switch --capture 0 --serial \
        /dev/cu.usbserial-1 --from 01-mail-and-repels --to 01-mail-and-repels \
        --mode testing --watch --runs-dir /var/lib/gamepilot/runs --options \
        retro-mail=20 --options super-repel=0" ^ medicine_defaults);
    build_run_case "omits --runs-dir when empty" ~runs_dir:""
      {|{"console":"console-a","program":"frlg.supplies","from":"01-mail-and-repels","to":"01-mail-and-repels","options":{"retro-mail":"20","super-repel":"0"}}|}
      ("gamepilot run frlg.supplies --backend switch --capture 0 --serial \
        /dev/cu.usbserial-1 --from 01-mail-and-repels --to 01-mail-and-repels \
        --mode testing --watch --options retro-mail=20 --options super-repel=0"
     ^ medicine_defaults);
    build_run_case "rejects invalid option value"
      {|{"console":"console-a","program":"frlg.supplies","options":{"retro-mail":"9999"}}|}
      "build error: --options retro-mail=9999: retro-mail is 0 to 999";
  ]

let test_external_runs _ =
  let lines =
    [
      "56269 /path/gamepilot_daemon --hub --watch-port 47901";
      "80610 /path/gamepilot_daemon --backend switch --serial \
       /dev/cu.usbserial-1 --checkpoint bdsp.underground --registry /tmp/watch";
    ]
  in
  let runs = External_runs.parse_ps_lines lines in
  assert_that
    (External_runs.match_console runs sample_console)
    (is_some_and
       (all_of
          [
            field
              (fun (r : External_runs.t) -> r.pid)
              (equal_to ~printer:string_of_int 80610);
            field
              (fun (r : External_runs.t) -> r.program)
              (equal_to ~printer:quoted "bdsp.underground");
            field
              (fun (r : External_runs.t) -> r.registry)
              (equal_to ~printer:[%show: string option] (Some "/tmp/watch"));
          ]))

let test_router_roundtrip _ =
  assert_that
    (router_console_roundtrip ())
    (equal_to ~printer:[%show: int list * bool]
       ~msg:"status codes, and the console listed after its upsert"
       ([ 200; 200; 200; 200; 200 ], true))

let test_router_error_codes _ =
  assert_that (router_error_codes ())
    (equal_to ~printer:[%show: int list] ~msg:"status codes"
       [ 400; 404; 404; 404 ])

let test_sequence_api _ =
  assert_that
    (Sequence_api.resume_id_of_path "/api/sequences/sweep-1/resume")
    (equal_to ~printer:[%show: string option] (Some "sweep-1"));
  assert_that
    (Sequence_api.resume_id_of_path "/api/sequences/a/b/resume")
    (equal_to ~printer:[%show: string option] None);
  let launch_req =
    Sequence_api.decode_launch
      (`Assoc
         [
           ("console", `String "console-a");
           ( "file",
             `String
               "src/games/pokemon/plza/sequences/language-sweep.sequence.json"
           );
           ("options", `Assoc [ ("languages", `String "en,ja") ]);
         ])
  in
  assert_bool "decode_launch succeeds" (Result.is_ok launch_req);
  let dir = Filename.temp_dir "gp_seq_api_" "" in
  let st =
    Run_manager.create
      ~config_path:(Filename.concat dir "c.json")
      ~runs_dir:dir ()
  in
  let code, _, body = Http_router.route st "GET" "/api/sequences" "" in
  assert_equal ~printer:string_of_int 200 code;
  let json = Yojson.Safe.from_string body in
  let open Yojson.Safe.Util in
  let catalog = json |> member "catalog" |> to_list in
  assert_bool "catalog lists plza-language-sweep"
    (List.exists
       (fun e -> e |> member "id" |> to_string = "plza-language-sweep")
       catalog);
  let served path =
    let code, _, _ = Http_router.route st "GET" path "" in
    code
  in
  assert_equal ~printer:string_of_int 200 (served "/sequences.js");
  assert_equal ~printer:string_of_int 200 (served "/queues.js")

let () =
  run_test_tt_main
    ("ui_api"
    >::: [
           "run_history parse_tsv" >:: test_parse_tsv;
           "run_history merge" >:: test_run_history_merge;
           "run_history series" >:: test_run_history_series;
           "programs_json includes frlg.supplies" >:: test_programs_json;
           "build_run_argv" >::: build_run_cases;
           "external_runs parses daemon line and skips hub"
           >:: test_external_runs;
           "http_router serves HTML/CSS/JS and console upsert roundtrip"
           >:: test_router_roundtrip;
           "http_router returns expected 400/404 status codes"
           >:: test_router_error_codes;
           "sequence_api decode, catalog, and /sequences.js"
           >:: test_sequence_api;
         ])

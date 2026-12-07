(* run.json for every run path (Run_record.run_json), the files a finished
   run leaves (start, finish), folder names, and what an old folder says of
   its run (Folder_facts), also on the golden folders the hub's reader is
   checked against (protocol/run_folders). *)

module R = Run_record

let case name input expectation = { Table_test.name; input; expectation }
let mail_glitch = [ ("game", "frlg"); ("program", "frlg.mail_glitch") ]

let info ?(options = []) kind ~program ~from_id ~to_id ~backend : R.info =
  { kind; program; from_id; to_id; backend; options }

let run_of info ~name ~checkpoint ~mode : R.run =
  {
    record = { dir = "/runs/" ^ name; name };
    info;
    checkpoint;
    mode;
    started_ms = 1000;
    attempt = None;
    events = None;
  }

let json run ending =
  Yojson.Safe.to_string (R.run_json run ~ended_ms:2000 ending)

let fail = Some { R.result = "fail"; at = "#2 talk"; reason = "no_text" }

(* Each run path's run.json, at the start and with its result. *)
let paths =
  [
    ( "a series' run, at the start",
      run_of
        (info Checkpoints ~program:mail_glitch ~from_id:"mg-01" ~to_id:"mg-03"
           ~backend:"switch")
        ~name:"r" ~checkpoint:"mg-02" ~mode:"testing",
      None,
      {|{"run":"r","kind":"checkpoints","game":"frlg","program":"frlg.mail_glitch","from":"mg-01","to":"mg-03","checkpoint":"mg-02","backend":"switch","mode":"testing","started_ms":1000}|}
    );
    ( "a series' run, failed",
      run_of
        (info Checkpoints ~program:mail_glitch ~from_id:"mg-01" ~to_id:"mg-03"
           ~backend:"mgba")
        ~name:"r" ~checkpoint:"mg-02" ~mode:"verification",
      fail,
      {|{"run":"r","kind":"checkpoints","game":"frlg","program":"frlg.mail_glitch","from":"mg-01","to":"mg-03","checkpoint":"mg-02","backend":"mgba","mode":"verification","started_ms":1000,"ended_ms":2000,"result":"fail","at":"#2 talk","reason":"no_text"}|}
    );
    ( "a run given the program's options",
      run_of
        (info Checkpoints ~program:mail_glitch ~from_id:"ac-01" ~to_id:"ac-02"
           ~backend:"mgba"
           ~options:[ ("item", "master-ball"); ("withdraw", "50") ])
        ~name:"r" ~checkpoint:"ac-01" ~mode:"testing",
      None,
      {|{"run":"r","kind":"checkpoints","game":"frlg","program":"frlg.mail_glitch","from":"ac-01","to":"ac-02","checkpoint":"ac-01","backend":"mgba","options":{"item":"master-ball","withdraw":"50"},"mode":"testing","started_ms":1000}|}
    );
    ( "attempt 2 of 4 of a run with retries, failed",
      {
        (run_of
           (info Checkpoints ~program:mail_glitch ~from_id:"mg-05"
              ~to_id:"mg-05" ~backend:"mgba")
           ~name:"r" ~checkpoint:"mg-05" ~mode:"verification")
        with
        attempt = Some (2, 4);
      },
      fail,
      {|{"run":"r","kind":"checkpoints","game":"frlg","program":"frlg.mail_glitch","from":"mg-05","to":"mg-05","checkpoint":"mg-05","backend":"mgba","mode":"verification","started_ms":1000,"attempt":2,"attempts":4,"ended_ms":2000,"result":"fail","at":"#2 talk","reason":"no_text"}|}
    );
    ( "a partial run from an event: its mode and range",
      {
        (run_of
           (info Checkpoints ~program:mail_glitch ~from_id:"mg-02"
              ~to_id:"mg-02" ~backend:"mgba")
           ~name:"r" ~checkpoint:"mg-02" ~mode:"from-event")
        with
        events = Some ("#13 trade_chding", "#14 exit_vermilion_house2");
      },
      Some { R.result = "pass"; at = ""; reason = "" },
      {|{"run":"r","kind":"checkpoints","game":"frlg","program":"frlg.mail_glitch","from":"mg-02","to":"mg-02","checkpoint":"mg-02","backend":"mgba","mode":"from-event","started_ms":1000,"from_event":"#13 trade_chding","to_event":"#14 exit_vermilion_house2","ended_ms":2000,"result":"pass","at":"","reason":""}|}
    );
    ( "the pre-flight",
      run_of
        (info Preflight ~program:mail_glitch ~from_id:"mg-01" ~to_id:"mg-01"
           ~backend:"switch")
        ~name:"p" ~checkpoint:"mg-01" ~mode:"preflight",
      Some { R.result = "pass"; at = ""; reason = "" },
      {|{"run":"p","kind":"preflight","game":"frlg","program":"frlg.mail_glitch","from":"mg-01","to":"mg-01","checkpoint":"mg-01","backend":"switch","mode":"preflight","started_ms":1000,"ended_ms":2000,"result":"pass","at":"","reason":""}|}
    );
    ( "one checkpoint of no program",
      run_of
        (info Checkpoint ~program:[] ~from_id:"x" ~to_id:"x" ~backend:"")
        ~name:"c" ~checkpoint:"x" ~mode:"single",
      None,
      {|{"run":"c","kind":"checkpoint","game":"","program":"","from":"x","to":"x","checkpoint":"x","backend":"","mode":"single","started_ms":1000}|}
    );
    ( "a one-shot program",
      run_of
        (info Program
           ~program:[ ("game", "frlg"); ("program", "frlg.start_menu_poc") ]
           ~from_id:"frlg.start_menu_poc" ~to_id:"frlg.start_menu_poc"
           ~backend:"")
        ~name:"g" ~checkpoint:"frlg.start_menu_poc" ~mode:"run",
      None,
      {|{"run":"g","kind":"program","game":"frlg","program":"frlg.start_menu_poc","from":"frlg.start_menu_poc","to":"frlg.start_menu_poc","checkpoint":"frlg.start_menu_poc","backend":"","mode":"run","started_ms":1000}|}
    );
    ( "the bring-up checks",
      run_of
        (info Bring_up ~program:[] ~from_id:"" ~to_id:"" ~backend:"switch")
        ~name:"b" ~checkpoint:"switch" ~mode:"bring-up",
      fail,
      {|{"run":"b","kind":"bring-up","game":"","program":"","from":"","to":"","checkpoint":"switch","backend":"switch","mode":"bring-up","started_ms":1000,"ended_ms":2000,"result":"fail","at":"#2 talk","reason":"no_text"}|}
    );
  ]
  |> List.map (fun (name, run, ending, expect) ->
         case name (fun () -> json run ending) expect)

let names =
  [
    ("a series' run", "2026-11-23-mg-05a-verification-12", "mg-05a verification");
    ("the pre-flight", "2026-11-23-mg-01-preflight-1", "mg-01 preflight");
    ("a partial run", "2026-11-24-mg-02-from-event-1", "mg-02 from-event");
    ("the bring-up checks", "2026-11-23-switch-bring-up-2", "switch bring-up");
    ( "a one-shot program",
      "2026-11-23-frlg.start_menu_poc-run-1",
      "frlg.start_menu_poc run" );
    ("a hand-made folder", "2026-11-23-switch-idle-3", "none");
    ("no date", "mg-07-testing-1", "none");
  ]
  |> List.map (fun (name, input, expect) ->
         case name
           (fun () ->
             match R.parse_name input with
             | Some (label, mode) -> label ^ " " ^ mode
             | None -> "none")
           expect)

let read path = In_channel.with_open_bin path In_channel.input_all

let temp_dir () =
  let dir = Filename.temp_file "run_record" "" in
  Sys.remove dir;
  dir

(* A run started and finished in a scratch runs folder: the files on disk. *)
let finished ?(kept = []) ending () =
  let runs_dir = temp_dir () in
  let info =
    info Preflight ~program:[] ~from_id:"mg-01" ~to_id:"mg-01" ~backend:"mgba"
  in
  let run =
    match R.start ~runs_dir info ~checkpoint:"mg-01" ~mode:"preflight" with
    | Ok run -> run
    | Error e -> failwith e
  in
  let started = read (R.path run.record "run.json") in
  List.iter (fun name -> R.write run.record name "png") kept;
  R.finish ~runs_dir run ~summary:"table\nPREFLIGHT verdict" ending;
  let ended = Yojson.Safe.from_string (read (R.path run.record "run.json")) in
  let field k = Yojson.Safe.Util.(member k ended |> to_string) in
  let rows =
    String.split_on_char '\n' (read (Filename.concat runs_dir "RESULTS.tsv"))
  in
  String.concat "; "
    [
      (if String.length started > 0 then "started" else "no start");
      field "kind" ^ " " ^ field "mode" ^ " " ^ field "result";
      String.trim (read (R.path run.record "summary.txt"));
      (if Sys.file_exists (R.path run.record "KEEP") then
         "KEEP: " ^ String.trim (read (R.path run.record "KEEP"))
       else "no KEEP");
      Yojson.Safe.to_string (Yojson.Safe.Util.member "kept_frames" ended);
      string_of_int (List.length (List.filter (( <> ) "") rows)) ^ " rows";
    ]

let files =
  [
    case "a pass: run.json, summary, RESULTS.tsv"
      (finished { result = "pass"; at = ""; reason = "" })
      "started; preflight preflight pass; table\n\
       PREFLIGHT verdict; no KEEP; null; 2 rows";
    case "a failure: and KEEP"
      (finished { result = "fail"; at = "preflight"; reason = "mismatch" })
      "started; preflight preflight fail; table\n\
       PREFLIGHT verdict; KEEP: a failing run; null; 2 rows";
    case "a pass with kept frames: KEEP, and run.json lists them"
      (finished
         ~kept:
           [
             "kept-shiny-shellder-summary-1.png";
             "proof-a.png";
             "kept-shiny-shellder-encounter-1.png";
           ]
         { result = "pass"; at = ""; reason = "" })
      "started; preflight preflight pass; table\n\
       PREFLIGHT verdict; KEEP: kept frames: \
       kept-shiny-shellder-encounter-1.png kept-shiny-shellder-summary-1.png; \
       [\"kept-shiny-shellder-encounter-1.png\",\"kept-shiny-shellder-summary-1.png\"]; \
       2 rows";
  ]

(* The folder names [create] gives, from a scratch runs folder holding
   [taken]: the number after the mode, or the error. *)
let created ?(taken = []) () () =
  let runs_dir = temp_dir () in
  Sys.mkdir runs_dir 0o755;
  List.iter
    (fun n ->
      Sys.mkdir
        (Filename.concat runs_dir
           (Printf.sprintf "%s-cp-testing-%d" (R.date ()) n))
        0o755)
    taken;
  match R.create ~runs_dir ~checkpoint:"cp" ~mode:"testing" with
  | Ok t -> List.nth (List.rev (String.split_on_char '-' t.name)) 0
  | Error _ -> "error"

(* [domains] runs at once, each starting [each] runs in one runs folder (two
   checkpoint runs started together, 2026-11-25, crashed with "File exists"):
   the folders made, the distinct names and the errors. *)
let raced ~domains ~each () =
  let runs_dir = Filename.concat (temp_dir ()) "runs" in
  let starts () =
    List.init each (fun _ ->
        R.create ~runs_dir ~checkpoint:"cp" ~mode:"verification")
  in
  let results =
    List.concat_map Domain.join
      (List.init domains (fun _ -> Domain.spawn starts))
  in
  let names = List.filter_map Result.to_option results in
  let errors = List.length results - List.length names in
  let distinct =
    List.length
      (List.sort_uniq compare (List.map (fun (t : R.t) -> t.name) names))
  in
  let made =
    List.length (List.filter (fun (t : R.t) -> Sys.is_directory t.dir) names)
  in
  Printf.sprintf "%d made, %d distinct, %d errors" made distinct errors

let runs_dir_a_file () =
  let file = temp_dir () in
  Out_channel.with_open_bin file (fun out -> Out_channel.output_string out "");
  match R.create ~runs_dir:file ~checkpoint:"cp" ~mode:"testing" with
  | Ok _ -> "made"
  | Error e -> if String.ends_with ~suffix:"not a folder" e then "error" else e

let folders =
  [
    case "an empty runs folder: -1" (created ()) "1";
    case "-1 and -2 taken: -3" (created ~taken:[ 1; 2 ] ()) "3";
    case "-1 taken, -2 free: -2, not past a gap"
      (created ~taken:[ 1; 3 ] ())
      "2";
    case "runs started at once (4 x 25): each its own folder, no error"
      (raced ~domains:4 ~each:25)
      "100 made, 100 distinct, 0 errors";
    case "the runs folder is a file: an error value" runs_dir_a_file "error";
  ]

(* An old folder's times: daemon.json's zero and the wire log's last line;
   the pre-flight's verdict from its story.log. *)
let folder_with files () =
  let dir = temp_dir () in
  Sys.mkdir dir 0o755;
  List.iter
    (fun (name, text) ->
      Out_channel.with_open_bin (Filename.concat dir name) (fun out ->
          Out_channel.output_string out text))
    files;
  Yojson.Safe.to_string (`Assoc (R.Folder_facts.of_folder dir))

let wire = {|{"t_ms":10.0}
{"t_ms":65000.5}
|}

let facts =
  [
    case "daemon.json and the wire log"
      (folder_with
         [
           ( "daemon.json",
             {|{"backend":"switch","clock_zero_unix_ms":1795500000000}|} );
           ("wire.jsonl", wire);
         ])
      {|{"backend":"switch","started_ms":1795500000000,"ended_ms":1795500065000}|};
    case "the backend from daemon.out"
      (folder_with
         [
           ("daemon.json", {|{"clock_zero_unix_ms":5}|});
           ("daemon.out", "board: DTR = 1\n");
         ])
      {|{"backend":"switch","started_ms":5}|};
  ]

(* The shared golden run folders (protocol/run_folders, outside the dune
   project, so found from the build dir): each folder's facts as facts.json
   says, which the hub's reader (daemon/src/run_history.cpp) is checked
   against too (daemon/tests/run_history_test.cpp). *)
let run_folders () =
  let rec up dir =
    let candidate =
      Filename.concat (Filename.concat dir "protocol") "run_folders"
    in
    if Sys.file_exists candidate then Some candidate
    else
      let parent = Filename.dirname dir in
      if parent = dir then None else up parent
  in
  up (Sys.getcwd ())

let shared_facts =
  match run_folders () with
  | None ->
      [ case "protocol/run_folders is found" (fun () -> "not found") "found" ]
  | Some root -> (
      match Yojson.Safe.from_file (Filename.concat root "facts.json") with
      | `Assoc cases ->
          List.map
            (fun (name, expect) ->
              case ("run_folders/" ^ name)
                (fun () ->
                  Yojson.Safe.to_string
                    (`Assoc
                       (R.Folder_facts.of_folder (Filename.concat root name))))
                (Yojson.Safe.to_string expect))
            cases
      | _ -> [ case "facts.json is an object" (fun () -> "not") "object" ])

let verdicts =
  [
    ( "passed",
      [ "x"; "[Preflight] mg-01: the save holds what it needs" ],
      {|[["result","pass"]]|} );
    ( "a mismatch",
      [ "[Preflight] mg-01: MISMATCH: not starting" ],
      {|[["result","fail"],["at","preflight"],["reason","MISMATCH: not starting"]]|}
    );
    ("never finished", [ "Soft reset: A + B + SELECT + START." ], "[]");
  ]
  |> List.map (fun (name, lines, expect) ->
         case ("pre-flight " ^ name)
           (fun () ->
             R.Folder_facts.preflight_verdict "mg-01" lines
             |> List.map (fun (k, v) -> `List [ `String k; v ])
             |> fun l -> Yojson.Safe.to_string (`List l))
           expect)

(* What a failed run saves: the state only where the backend keeps states. *)
let failure_saves =
  let saved save_states =
    String.concat " " (List.map fst (R.failure_saves ~save_states))
  in
  [
    case "a failure on mGBA: its frame and its state"
      (fun () -> saved true)
      "failure.png failure.ss";
    case "a failure on the Switch: its frame only (no save states)"
      (fun () -> saved false)
      "failure.png";
  ]

(* Which recorded frames a contact sheet shows (Frame_sheet), and their labels. *)
let frame_sheet =
  let module F = R.Frame_sheet in
  let line n t why =
    Printf.sprintf
      {|{"file":"%06d.jpg","n":%d,"t_ms":%.1f,"step":"walk","why":"%s"}|} n n t
      why
  in
  let index =
    String.concat "\n"
      (List.init 10 (fun i ->
           line (i + 1)
             (float_of_int (i * 1000) +. 0.5)
             (if i = 0 then "step" else "tick")))
  in
  let window ?every_s ?from_s ?to_s max = { F.every_s; from_s; to_s; max } in
  let picked w =
    match F.of_index index with
    | Error e -> e
    | Ok frames -> String.concat ", " (List.map F.label (F.pick w frames))
  in
  [
    case "every frame when they fit"
      (fun () -> picked (window 20))
      "0:00 walk step, 0:01 walk, 0:02 walk, 0:03 walk, 0:04 walk, 0:05 walk, \
       0:06 walk, 0:07 walk, 0:08 walk, 0:09 walk";
    case "the span fitted into max frames"
      (fun () -> picked (window 4))
      "0:00 walk step, 0:03 walk, 0:06 walk, 0:09 walk";
    case "--step, --from and --to"
      (fun () -> picked (window ~every_s:2. ~from_s:3. ~to_s:8. 20))
      "0:03 walk, 0:05 walk, 0:07 walk";
    case "a line that is not a frame"
      (fun () ->
        match F.of_index (line 1 0. "tick" ^ "\n\n{\"n\":2}") with
        | Ok _ -> "ok"
        | Error e -> e)
      "index.jsonl line 3 is not a frame";
  ]

let () =
  Table_test.run "run_record"
    (paths @ names @ files @ folders @ facts @ shared_facts @ verdicts
   @ failure_saves @ frame_sheet)

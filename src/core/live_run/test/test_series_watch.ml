(* A series' record where the hub reads it (Series_watch): written at the
   start, rewritten at each change, none without a watch page. *)

let info : Run_record.info =
  {
    kind = Checkpoints;
    program = [ ("game", "frlg"); ("program", "frlg.mail_glitch") ];
    from_id = "mg-01";
    to_id = "mg-02";
    backend = "mgba";
    options = [];
  }

let temp_dir () =
  let dir = Filename.temp_file "series_watch" "" in
  Sys.remove dir;
  dir

let watch registry : Daemon_process.watch =
  { listen = "127.0.0.1"; port = 0; token = "t"; registry }

let run name : Run_record.run =
  {
    record = { dir = "/runs/" ^ name; name };
    info;
    checkpoint = "mg-01";
    mode = "testing";
    started_ms = 1000;
    attempt = None;
    events = None;
  }

(* The record's field [name], as JSON text, or "none" with no file. *)
let field registry series name =
  match Series_watch.id series with
  | None -> "no id"
  | Some id -> (
      let path = Series_watch.file ~registry id in
      match Yojson.Safe.from_file path with
      | `Assoc fields ->
          Option.fold ~none:"absent" ~some:Yojson.Safe.to_string
            (List.assoc_opt name fields)
      | _ -> "not an object"
      | exception Sys_error _ -> "none")

let expect what got want =
  Table_test.report what
    (if got = want then Ok () else Error (Printf.sprintf "%s, not %s" got want))

let () =
  let registry = temp_dir () in
  let series =
    Series_watch.start
      (Some (watch registry))
      info ~mode:"testing" [ "mg-01"; "mg-02" ]
  in
  expect "started: the series is running"
    (field registry series "result")
    {|"running"|};
  expect "started: its pid is the runner's"
    (field registry series "pid")
    (string_of_int (Unix.getpid ()));
  Series_watch.run_started series (run "r1") ~n:1;
  expect "a run started: it is the one going"
    (field registry series "run")
    {|"r1"|};
  Series_watch.run_ended series (run "r1")
    { result = "pass"; at = ""; reason = "" };
  expect "the run ended: none going" (field registry series "run") "absent";
  Series_watch.finished series ~passed:true;
  expect "finished: passed" (field registry series "result") {|"pass"|};
  let unwatched = Series_watch.start None info ~mode:"testing" [ "mg-01" ] in
  Series_watch.run_started unwatched (run "r2") ~n:1;
  expect "no watch page: no record" (field registry unwatched "result") "no id";
  let sequence_step =
    Series_record.sequence_step ~seq_id:"sweep-20261210-120000"
      ~sequence_id:"plza.language-sweep" ~title:"PLZA Sweep" ~total_steps:32
      ~iteration:2 ~total_iterations:8 ~program:"pokemon_home.bank-plza"
      ~options:[ ("language", "es-419") ]
  in
  let seq_series =
    Series_watch.with_sequence (sequence_step ~step:7 ()) (fun () ->
        Series_watch.start
          (Some (watch registry))
          info ~mode:"testing" [ "mg-01" ])
  in
  expect "sequence series id is <seq_id>-<step>"
    (Option.value ~default:"none" (Series_watch.id seq_series))
    "sweep-20261210-120000-7";
  expect "sequence field written to series record"
    (field registry seq_series "sequence")
    {|{"seq_id":"sweep-20261210-120000","sequence_id":"plza.language-sweep","title":"PLZA Sweep","step":7,"total_steps":32,"iteration":2,"total_iterations":8,"program":"pokemon_home.bank-plza","options":{"language":"es-419"}}|};
  let listed : Series_record.listed_step list =
    [
      {
        title = "Shiny Seel";
        checkpoint = "05-seel";
        state = Out_of_tries;
        tries = 8;
        budget = 8;
      };
      {
        title = "Egg";
        checkpoint = "06-egg";
        state = Running;
        tries = 1;
        budget = 4;
      };
    ]
  in
  let queue_series =
    Series_watch.with_sequence (sequence_step ~listed ~step:8 ()) (fun () ->
        Series_watch.start
          (Some (watch registry))
          info ~mode:"testing" [ "mg-01" ])
  in
  let listed_written =
    match Yojson.Safe.from_string (field registry queue_series "sequence") with
    | `Assoc fields -> Yojson.Safe.to_string (List.assoc "listed" fields)
    | _ -> "not an object"
  in
  expect "a queue's list is written in order" listed_written
    {|[{"title":"Shiny Seel","checkpoint":"05-seel","state":"out_of_tries","tries":8,"budget":8},{"title":"Egg","checkpoint":"06-egg","state":"running","tries":1,"budget":4}]|};
  Table_test.finish ()

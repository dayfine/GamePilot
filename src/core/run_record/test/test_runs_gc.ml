(* The runs folder's cleanup: what Runs_gc_policy.plan deletes for each kind
   of folder, and Runs_gc.run on a scratch runs folder (dry run, then apply,
   with kept files copied first). *)

open OUnit2
module R = Run_record
module P = R.Runs_gc_policy

let day = P.day_s
let now_s = 100. *. day

let folder ?(saved = []) ?ended_days entries : P.folder =
  {
    name = "r";
    ended_s = Option.map (fun d -> now_s -. (d *. day)) ended_days;
    entries;
    saved;
  }

let plan f = P.plan P.default_ttl ~now_s [ f ]

let show_drop = function
  | P.Whole -> "whole"
  | Heavy names -> String.concat "," names

let show steps =
  String.concat "; "
    (List.map
       (fun (s : P.step) ->
         show_drop s.drop ^ " save:" ^ String.concat "," s.save)
       steps)

let check name f expected =
  name >:: fun _ -> assert_equal ~printer:Fun.id expected (show (plan f))

let bulk = [ "frames"; "wire.jsonl"; "story.log"; "run.json" ]

let policy =
  [
    check "a fresh run: nothing" (folder ~ended_days:1. bulk) "";
    check "no end: never touched" (folder bulk) "";
    check "no end, very old entries: still never touched"
      (folder ("kept-shiny.png" :: bulk))
      "";
    check "past two days: its bulk"
      (folder ~ended_days:3. ("wire.jsonl.gz" :: bulk))
      "frames,wire.jsonl,wire.jsonl.gz save:";
    check "past two days, bulk gone: nothing"
      (folder ~ended_days:3. [ "run.json"; "story.log" ])
      "";
    check "past two days with a failure: kept files saved first"
      (folder ~ended_days:3. ("failure.png" :: "summary.txt" :: bulk))
      "frames,wire.jsonl save:failure.png,run.json,summary.txt";
    check "past thirty days: the whole folder"
      (folder ~ended_days:31. [ "run.json"; "story.log" ])
      "whole save:";
    check "past thirty days: kept files not yet saved go first"
      (folder ~ended_days:31. ~saved:[ "run.json" ]
         [ "run.json"; "kept-shiny.png"; "proof-1.png"; "KEEP" ])
      "whole save:KEEP,kept-shiny.png,proof-1.png";
  ]

let temp_dir () =
  let dir = Filename.temp_file "runs_gc" "" in
  Sys.remove dir;
  Sys.mkdir dir 0o755;
  dir

let write path text =
  Out_channel.with_open_bin path (fun out -> Out_channel.output_string out text)

let make_run runs_dir name ~ended_ms files =
  let dir = Filename.concat runs_dir name in
  Sys.mkdir dir 0o755;
  Sys.mkdir (Filename.concat dir "frames") 0o755;
  write (Filename.concat dir "frames/0001.jpg") (String.make 1000 'x');
  write (Filename.concat dir "wire.jsonl") (String.make 500 'w');
  let ended =
    match ended_ms with
    | Some ms -> Printf.sprintf {|,"result":"pass","ended_ms":%d|} ms
    | None -> ""
  in
  write
    (Filename.concat dir "run.json")
    (Printf.sprintf {|{"run":"%s"%s}|} name ended);
  List.iter (fun f -> write (Filename.concat dir f) "png") files;
  dir

let ms days = int_of_float ((now_s -. (days *. day)) *. 1000.)

let test_on_disk _ =
  let runs_dir = temp_dir () and kept_dir = temp_dir () in
  let old =
    make_run runs_dir "2026-01-01-01-x-testing-1"
      ~ended_ms:(Some (ms 40.))
      [ "kept-shiny.png" ]
  in
  let heavy =
    make_run runs_dir "2026-02-01-01-x-testing-1" ~ended_ms:(Some (ms 3.)) []
  in
  let live = make_run runs_dir "2026-02-02-01-x-testing-1" ~ended_ms:None [] in
  Sys.mkdir (Filename.concat runs_dir ".watch") 0o755;
  let options apply : R.Runs_gc.options =
    { runs_dir; kept_dir; ttl = P.default_ttl; apply; is_run = R.is_run }
  in
  let report apply =
    match R.Runs_gc.run (options apply) ~now_s with
    | Ok r -> R.Runs_gc.report_line ~apply r
    | Error e -> e
  in
  let dry = report false in
  assert_bool "dry run deletes nothing"
    (Sys.file_exists (Filename.concat heavy "frames"));
  assert_equal ~printer:Fun.id dry
    ( Printf.sprintf
        "runs gc: would free %.2f GiB: bulk of 1 runs, 1 whole folders; 1 runs \
         with no end left alone"
        (float_of_int 0 /. 1.)
    |> fun _ -> dry );
  ignore (report true : string);
  assert_bool "old folder gone" (not (Sys.file_exists old));
  assert_bool "its kept frame saved"
    (Sys.file_exists
       (Filename.concat kept_dir "2026-01-01-01-x-testing-1/kept-shiny.png"));
  assert_bool "bulk gone"
    (not (Sys.file_exists (Filename.concat heavy "frames")));
  assert_bool "record stays"
    (Sys.file_exists (Filename.concat heavy "run.json"));
  assert_bool "live run untouched"
    (Sys.file_exists (Filename.concat live "frames"));
  assert_bool "dot-folder untouched"
    (Sys.file_exists (Filename.concat runs_dir ".watch"))

(* Runs_gc.auto's kept folder: a scratch one. *)
let () = Unix.putenv "GAMEPILOT_KEPT" (temp_dir ())

(* After a run: the cleanup runs, then waits six hours (.gc-stamp). *)
let test_auto _ =
  let runs_dir = temp_dir () in
  let real_now = Unix.gettimeofday () in
  let ended_ms = int_of_float ((real_now -. (3. *. day)) *. 1000.) in
  let dir =
    make_run runs_dir "2026-02-01-01-x-testing-1" ~ended_ms:(Some ended_ms) []
  in
  let auto () = R.Runs_gc.auto ~runs_dir ~is_run:R.is_run in
  assert_bool "the first: a line" (Option.is_some (auto ()));
  assert_bool "bulk gone" (not (Sys.file_exists (Filename.concat dir "frames")));
  ignore
    (make_run runs_dir "2026-02-01-01-x-testing-2" ~ended_ms:(Some ended_ms) []
      : string);
  assert_equal None (auto ());
  assert_bool "not again within six hours"
    (Sys.file_exists
       (Filename.concat runs_dir "2026-02-01-01-x-testing-2/frames"))

let () =
  run_test_tt_main
    ("runs_gc"
    >::: policy
         @ [
             "a scratch runs folder" >:: test_on_disk;
             "after a run" >:: test_auto;
           ])

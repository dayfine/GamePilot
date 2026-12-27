(* The runs folder's cleanup: what Runs_gc_policy.plan deletes for each kind
   of folder, and Runs_gc.run on a scratch runs folder (dry run, then apply,
   with kept files copied first). *)

open OUnit2
open Matchers
module R = Run_record
module P = R.Runs_gc_policy

type drop = P.drop = Heavy of string list | Whole [@@deriving show]

type step = P.step = { folder : string; save : string list; drop : drop }
[@@deriving show]

type report = R.Runs_gc.report = {
  heavy : int;
  whole : int;
  bytes : int;
  unended : int;
  errors : string list;
}
[@@deriving test_matcher]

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

let check name f expected =
  name >:: fun _ ->
  assert_that (plan f) (equal_to ~printer:[%show: step list] expected)

let step ?(save = []) drop = { folder = "r"; save; drop }
let bulk = [ "frames"; "wire.jsonl"; "story.log"; "run.json" ]

let policy =
  [
    check "a fresh run: nothing" (folder ~ended_days:1. bulk) [];
    check "no end: never touched" (folder bulk) [];
    check "no end, very old entries: still never touched"
      (folder ("kept-shiny.png" :: bulk))
      [];
    ( "no result, written to within a day: no end yet" >:: fun _ ->
      assert_that
        (P.end_of_idle ~now_s ~last_write_s:(now_s -. (0.5 *. day)))
        is_none );
    ( "no result, quiet for a day: ended at its last write" >:: fun _ ->
      assert_that
        (P.end_of_idle ~now_s ~last_write_s:(now_s -. day))
        (is_some_and (equal_to (now_s -. day))) );
    check "past two days: its bulk"
      (folder ~ended_days:3. ("wire.jsonl.gz" :: bulk))
      [ step (Heavy [ "frames"; "wire.jsonl"; "wire.jsonl.gz" ]) ];
    check "past two days, bulk gone: nothing"
      (folder ~ended_days:3. [ "run.json"; "story.log" ])
      [];
    check "past two days with a failure: kept files saved first"
      (folder ~ended_days:3. ("failure.png" :: "summary.txt" :: bulk))
      [
        step
          ~save:[ "failure.png"; "run.json"; "summary.txt" ]
          (Heavy [ "frames"; "wire.jsonl" ]);
      ];
    check "past thirty days: the whole folder"
      (folder ~ended_days:31. [ "run.json"; "story.log" ])
      [ step Whole ];
    check "past thirty days: kept files not yet saved go first"
      (folder ~ended_days:31. ~saved:[ "run.json" ]
         [ "run.json"; "kept-shiny.png"; "proof-1.png"; "KEEP" ])
      [ step ~save:[ "KEEP"; "kept-shiny.png"; "proof-1.png" ] Whole ];
  ]

(* OUnit runs cases in forked workers that inherit one temp-name generator
   (the module-level [temp_dir] below seeds it before the fork), so workers
   draw the same names. [Filename.temp_dir] makes the folder in one mkdir and
   tries the next name on a clash, so no worker takes a name another already
   holds. *)
let temp_dir () = Filename.temp_dir "runs_gc" ""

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
let exists path = assert_that (Sys.file_exists path) (equal_to true)
let gone path = assert_that (Sys.file_exists path) (equal_to false)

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
  let hand = Filename.concat runs_dir "notes" in
  Sys.mkdir hand 0o755;
  write (Filename.concat hand "todo.txt") "hand-made";
  let options apply : R.Runs_gc.options =
    { runs_dir; kept_dir; ttl = P.default_ttl; apply; is_run = R.is_run }
  in
  let counts ~bytes =
    match_report ~heavy:(equal_to 1) ~whole:(equal_to 1) ~bytes
      ~unended:(equal_to 1) ~errors:is_empty
  in
  assert_that
    (R.Runs_gc.run (options false) ~now_s)
    (is_ok_and_holds (counts ~bytes:(gt (module Int_ord) 0)));
  exists (Filename.concat heavy "frames");
  exists old;
  assert_that
    (R.Runs_gc.run (options true) ~now_s)
    (is_ok_and_holds (counts ~bytes:__));
  gone old;
  exists (Filename.concat kept_dir "2026-01-01-01-x-testing-1/kept-shiny.png");
  gone (Filename.concat heavy "frames");
  exists (Filename.concat heavy "run.json");
  exists (Filename.concat live "frames");
  exists (Filename.concat runs_dir ".watch");
  exists (Filename.concat hand "todo.txt")

(* The kept folder shares a picture's bytes with the run folder and holds its
   own copy of a record; saving again leaves the same names and no other. *)
let test_kept_shares_pictures _ =
  let runs_dir = temp_dir () and kept_dir = temp_dir () in
  let name = "2026-02-01-01-x-testing-1" in
  let run_dir =
    make_run runs_dir name ~ended_ms:(Some (ms 1.)) [ "failure.png" ]
  in
  let save () = R.Kept_files.save_run ~kept_dir ~run_dir in
  let names_of path = (Unix.stat path).st_nlink in
  let kept file = Filename.concat (Filename.concat kept_dir name) file in
  assert_that (save ()) (is_ok_and_holds __);
  assert_that (save ()) (is_ok_and_holds __);
  assert_that (names_of (kept "failure.png")) (equal_to 2);
  assert_that (names_of (kept "run.json")) (equal_to 1);
  assert_that
    (R.Kept_files.saved ~kept_dir ~run:name)
    (equal_to ~printer:[%show: string list] [ "failure.png"; "run.json" ])

(* A run with no result (one that died; a console session, whatever its
   run.json's ended_ms says) is left alone while its folder was written to
   within a day, and loses its bulk two days after its last write. *)
let test_no_result _ =
  let runs_dir = temp_dir () and kept_dir = temp_dir () in
  let written_s = Unix.gettimeofday () in
  let died = make_run runs_dir "2026-02-01-01-x-testing-1" ~ended_ms:None [] in
  let session = make_run runs_dir "console-a-manual-1" ~ended_ms:None [] in
  write
    (Filename.concat session "run.json")
    {|{"kind":"daemon","started_ms":1,"ended_ms":2}|};
  let run ~days_later =
    R.Runs_gc.run
      {
        runs_dir;
        kept_dir;
        ttl = P.default_ttl;
        apply = true;
        is_run = R.is_run;
      }
      ~now_s:(written_s +. (days_later *. day))
  in
  let counts ~heavy ~unended =
    is_ok_and_holds
      (match_report ~heavy:(equal_to heavy) ~whole:(equal_to 0) ~bytes:__
         ~unended:(equal_to unended) ~errors:is_empty)
  in
  assert_that (run ~days_later:0.5) (counts ~heavy:0 ~unended:2);
  exists (Filename.concat session "frames");
  assert_that (run ~days_later:3.) (counts ~heavy:2 ~unended:0);
  gone (Filename.concat died "frames");
  gone (Filename.concat session "wire.jsonl");
  exists (Filename.concat session "run.json")

(* A run-shaped symlink in the runs folder is not a run folder: the gc never
   follows it into its target. *)
let test_symlink _ =
  let runs_dir = temp_dir () and kept_dir = temp_dir () in
  let target =
    make_run (temp_dir ()) "2026-01-01-01-x-testing-1"
      ~ended_ms:(Some (ms 40.))
      []
  in
  let link = Filename.concat runs_dir "2026-01-01-01-x-testing-1" in
  Unix.symlink target link;
  let options : R.Runs_gc.options =
    { runs_dir; kept_dir; ttl = P.default_ttl; apply = true; is_run = R.is_run }
  in
  assert_that
    (R.Runs_gc.run options ~now_s)
    (is_ok_and_holds
       (match_report ~heavy:(equal_to 0) ~whole:(equal_to 0) ~bytes:__
          ~unended:(equal_to 0) ~errors:is_empty));
  exists link;
  exists (Filename.concat target "frames")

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
  assert_that (auto ()) (is_some_and __);
  gone (Filename.concat dir "frames");
  ignore
    (make_run runs_dir "2026-02-01-01-x-testing-2" ~ended_ms:(Some ended_ms) []
      : string);
  assert_that (auto ()) is_none;
  exists (Filename.concat runs_dir "2026-02-01-01-x-testing-2/frames")

let () =
  run_test_tt_main
    ("runs_gc"
    >::: policy
         @ [
             "a scratch runs folder" >:: test_on_disk;
             "the kept folder shares pictures" >:: test_kept_shares_pictures;
             "runs with no result" >:: test_no_result;
             "a symlinked run folder" >:: test_symlink;
             "after a run" >:: test_auto;
           ])

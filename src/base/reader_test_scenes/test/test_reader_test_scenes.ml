open OUnit2
open Matchers
module S = Reader_test_scenes

let mk_frame theme file probes : S.scene_frame =
  match S.parse_scene_frame (theme ^ "/" ^ file, probes) with
  | Ok frame -> frame
  | Error e -> assert_failure e

let sample_frames =
  [
    mk_frame "meadow" "alert-left.jpg" [];
    mk_frame "meadow" "calm-grass.png" [];
    mk_frame "battle" "hp-full.jpg" [];
    mk_frame "menus" "main-open.jpg" [];
  ]

let test_parse_scene_frame _ =
  (match S.parse_scene_frame ("./meadow/alert-left.jpg", []) with
  | Ok f ->
      assert_that f.theme (equal_to "meadow");
      assert_that f.name (equal_to "alert-left");
      assert_that f.path (equal_to "./meadow/alert-left.jpg")
  | Error e -> assert_failure e);
  assert_bool "flat filename fails"
    (Result.is_error (S.parse_scene_frame ("alert-left.jpg", [])));
  assert_bool "nested path fails"
    (Result.is_error (S.parse_scene_frame ("a/b/c.jpg", [])))

let test_load_scenes _ =
  let tmp = Filename.temp_file "scenes" ".probes.jsonl" in
  Fun.protect
    ~finally:(fun () -> Sys.remove tmp)
    (fun () ->
      let oc = open_out tmp in
      output_string oc
        "{\"image\":\"meadow/a.jpg\",\"probes\":{}}\n\
         {\"image\":\"battle/b.png\",\"probes\":{}}\n";
      close_out oc;
      match S.load_scenes tmp with
      | Ok [ a; b ] ->
          assert_that (a.theme, a.name) (equal_to ("meadow", "a"));
          assert_that (b.theme, b.name) (equal_to ("battle", "b"))
      | Ok _ -> assert_failure "expected two frames"
      | Error e -> assert_failure e)

let test_theme_frames_partition _ =
  let part = S.theme_frames ~theme:"meadow" sample_frames in
  assert_that
    (List.map (fun (f : S.scene_frame) -> f.name) part.in_theme)
    (equal_to [ "alert-left"; "calm-grass" ]);
  assert_that
    (List.map
       (fun (f : S.scene_frame) -> f.theme ^ "/" ^ f.name)
       part.other_themes)
    (equal_to [ "battle/hp-full"; "menus/main-open" ])

let test_check_theme_passes _ =
  let expected = [ ("alert-left", true); ("calm-grass", false) ] in
  let check (frame : S.scene_frame) want =
    let got = frame.name = "alert-left" in
    if got = want then Ok ()
    else Error (Printf.sprintf "got %b, want %b" got want)
  in
  assert_that
    (S.check_theme ~theme:"meadow" ~frames:sample_frames ~expected ~check)
    (equal_to (Ok ()))

let test_check_theme_detects_missing_unknown_duplicate_and_failure _ =
  let expected =
    [ ("alert-left", false); ("alert-left", false); ("ghost", true) ]
  in
  let check (frame : S.scene_frame) want =
    let got = frame.name = "alert-left" in
    if got = want then Ok () else Error "mismatch"
  in
  match
    S.check_theme ~theme:"meadow" ~frames:sample_frames ~expected ~check
  with
  | Ok () -> assert_failure "expected errors"
  | Error errs ->
      let texts = List.map S.format_theme_error errs in
      assert_bool "duplicate expectation reported"
        (List.exists
           (fun s -> String.starts_with ~prefix:"alert-left: duplicate" s)
           texts);
      assert_bool "unknown expectation reported"
        (List.exists
           (fun s -> String.starts_with ~prefix:"ghost: expectation names no" s)
           texts);
      assert_bool "missing expectation reported"
        (List.exists
           (fun s ->
             String.starts_with
               ~prefix:"meadow/calm-grass.png (calm-grass): missing" s)
           texts);
      assert_bool "check failure reported"
        (List.exists
           (fun s ->
             String.starts_with ~prefix:"meadow/alert-left.jpg: mismatch" s)
           texts)

let test_check_theme_empty _ =
  match
    S.check_theme ~theme:"missing" ~frames:sample_frames ~expected:[]
      ~check:(fun _ () -> Ok ())
  with
  | Error [ S.Empty_theme "missing" ] -> ()
  | _ -> assert_failure "expected Empty_theme"

let test_check_cross_theme_passes_with_allowlist _ =
  let read (frame : S.scene_frame) =
    if frame.theme = "battle" && frame.name = "hp-full" then Some "minimap"
    else None
  in
  let allowlist : S.allow_entry list =
    [ { theme = "battle"; name = "hp-full"; reason = "HUD overlaps minimap" } ]
  in
  assert_that
    (S.check_cross_theme ~theme:"meadow" ~frames:sample_frames ~allowlist ~read
       ())
    (equal_to (Ok ()))

let test_check_cross_theme_reports_unexpected_stale_and_blank_reason _ =
  let read (frame : S.scene_frame) =
    if frame.theme = "menus" then Some "false-hit" else None
  in
  let allowlist : S.allow_entry list =
    [
      { theme = "battle"; name = "hp-full"; reason = "no longer matches" };
      { theme = "menus"; name = "main-open"; reason = "   " };
    ]
  in
  match
    S.check_cross_theme ~theme:"meadow" ~frames:sample_frames ~allowlist ~read
      ()
  with
  | Ok () -> assert_failure "expected errors"
  | Error errs -> (
      let texts = List.map S.format_cross_theme_error errs in
      assert_bool "stale allowlist reported"
        (List.exists
           (fun s -> String.starts_with ~prefix:"battle/hp-full: stale" s)
           texts);
      assert_bool "blank reason reported"
        (List.exists
           (fun s -> String.starts_with ~prefix:"menus/main-open: allowlist" s)
           texts);
      let unexpected_only =
        S.check_cross_theme ~theme:"meadow" ~frames:sample_frames ~read ()
      in
      match unexpected_only with
      | Error [ S.Unexpected_match { frame; reading = "false-hit" } ] ->
          assert_that frame.path (equal_to "menus/main-open.jpg")
      | _ -> assert_failure "expected single Unexpected_match")

let () =
  run_test_tt_main
    ("reader_test_scenes"
    >::: [
           "parse_scene_frame" >:: test_parse_scene_frame;
           "load_scenes" >:: test_load_scenes;
           "theme_frames partition" >:: test_theme_frames_partition;
           "check_theme passes" >:: test_check_theme_passes;
           "check_theme detects gaps, unknowns, duplicates, and failures"
           >:: test_check_theme_detects_missing_unknown_duplicate_and_failure;
           "check_theme flags empty theme" >:: test_check_theme_empty;
           "check_cross_theme passes with allowlist"
           >:: test_check_cross_theme_passes_with_allowlist;
           "check_cross_theme reports unexpected, stale, and blank reason"
           >:: test_check_cross_theme_reports_unexpected_stale_and_blank_reason;
         ])

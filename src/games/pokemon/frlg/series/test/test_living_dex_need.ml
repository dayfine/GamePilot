(* Living_dex_need: whether a save still needs a shiny met by chance, and the
   living-dex slot it would fill. *)

open OUnit2
open Matchers
open Frlg_series
module L = Frlg_actions.Census_ledger

let save = Census_cache.Console "B"

let lines : L.line list =
  [
    { species = "rhyhorn"; wanted = 2; also = [ "rhydon" ] };
    { species = "chansey"; wanted = 1; also = [] };
  ]

let row box pos species there : Living_dex_file.row =
  {
    box;
    pos;
    species;
    there;
    shiny = Option.map (Fun.const true) there;
    waits = None;
    status = (if there = None then Empty else Filled);
  }

let file ?rhyhorn ?rhydon ?chansey () : Living_dex_file.t =
  {
    save = Census_cache.key save;
    updated_at = "2026-12-21T00:00:00Z";
    from = "test";
    stale_since = None;
    rows =
      [
        row 11 20 "rhyhorn" rhyhorn;
        row 11 21 "rhydon" rhydon;
        row 11 22 "chansey" chansey;
      ];
  }

let have shiny : Dex_have.t =
  {
    save = Census_cache.key save;
    read_at = "2026-12-21T00:00:00Z";
    from = "test";
    shiny;
    unchecked = 0;
  }

let text = Option.value ~default:"none"

let fills name shiny file species want =
  name >:: fun _ ->
  assert_that
    (text (Living_dex_need.open_stage lines (have shiny) file species))
    (equal_to ~printer:Fun.id want)

let result_text = function Ok stage -> text stage | Error e -> "error: " ^ e

let asked ?dir console want _ =
  assert_that
    (result_text (Living_dex_need.of_console ?dir console "chansey"))
    (equal_to ~printer:Fun.id want)

let cases =
  [
    fills "none yet: its own slot" [] (file ()) "rhyhorn" "rhyhorn";
    fills "one of two, its own slot held: the later stage's"
      [ ("rhyhorn", 1) ]
      (file ~rhyhorn:"rhyhorn" ())
      "rhyhorn" "rhydon";
    fills "the line has its count: not needed"
      [ ("rhyhorn", 1); ("rhydon", 1) ]
      (file ~rhyhorn:"rhyhorn" ~rhydon:"rhydon" ())
      "rhyhorn" "none";
    fills "the count is had outside its slots: not needed"
      [ ("chansey", 1) ]
      (file ()) "chansey" "none";
    fills "short, but no slot of its stages is open"
      [ ("rhyhorn", 1) ]
      (file ~rhyhorn:"rhyhorn" ~rhydon:"machoke" ())
      "rhyhorn" "none";
    "no console" >:: asked None "error: the run has no console";
    ( "no file kept yet" >:: fun ctx ->
      asked
        ~dir:(Filename.temp_dir "living_dex_need_" "")
        (Some "B") "error: the save has no have file yet" ctx );
    ( "the save's kept files" >:: fun ctx ->
      let dir = Filename.temp_dir "living_dex_need_" "" in
      assert_that (Dex_have.store ~dir save (have [])) (equal_to (Ok ()));
      assert_that (Living_dex_file.write ~dir save (file ())) (equal_to (Ok ()));
      asked ~dir (Some "B") "chansey" ctx );
  ]

let () = run_test_tt_main ("living dex need" >::: cases)
